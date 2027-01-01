// celler-upload accepts uploads in the protocol of a Nix HTTP binary cache, which Celler
// doesn't support, and sends them to Celler's own API.
package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/http/httputil"
	"net/url"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/klauspost/compress/zstd"
)

const (
	maxNarInfoSize = 1 << 20
	// Nix sends the narinfo right after the NAR.
	narLifetime = 10 * time.Minute
)

type narInfo struct {
	Cache         string   `json:"cache"`
	StorePathHash string   `json:"store_path_hash"`
	StorePath     string   `json:"store_path"`
	References    []string `json:"references"`
	Deriver       string   `json:"deriver,omitempty"`
	// Celler signs the paths itself.
	Sigs    []string `json:"sigs"`
	CA      string   `json:"ca,omitempty"`
	NarHash string   `json:"nar_hash"`
	NarSize int64    `json:"nar_size"`

	url         string
	compression string
}

func parseNarInfo(cache, hash string, body []byte) (*narInfo, error) {
	info := &narInfo{
		Cache:         cache,
		StorePathHash: hash,
		References:    []string{},
		Sigs:          []string{},
	}
	for line := range strings.Lines(string(body)) {
		key, value, _ := strings.Cut(strings.TrimSpace(line), ":")
		value = strings.TrimSpace(value)
		switch key {
		case "StorePath":
			info.StorePath = value
		case "URL":
			info.url = value
		case "Compression":
			info.compression = value
		case "NarHash":
			info.NarHash = value
		case "NarSize":
			size, err := strconv.ParseInt(value, 10, 64)
			if err != nil {
				return nil, fmt.Errorf("bad NarSize: %w", err)
			}
			info.NarSize = size
		case "References":
			info.References = append(info.References, strings.Fields(value)...)
		case "Deriver":
			if value != "unknown-deriver" {
				info.Deriver = value
			}
		case "CA":
			info.CA = value
		}
	}
	if info.StorePath == "" || info.url == "" || info.NarHash == "" || info.NarSize <= 0 {
		return nil, fmt.Errorf("the narinfo is incomplete")
	}
	return info, nil
}

func decompress(nar io.Reader, compression string) (io.ReadCloser, error) {
	switch compression {
	case "none":
		return io.NopCloser(nar), nil
	case "zstd":
		decoder, err := zstd.NewReader(nar)
		if err != nil {
			return nil, err
		}
		return decoder.IOReadCloser(), nil
	}
	return nil, fmt.Errorf("unsupported compression %q", compression)
}

// narStore keeps NARs until their narinfo arrives. Two uploads can send the same NAR at the
// same time, so each name has a list.
type narStore struct {
	mu   sync.Mutex
	nars map[string][]*os.File
}

func (s *narStore) add(name string, nar *os.File) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.nars[name] = append(s.nars[name], nar)
	time.AfterFunc(narLifetime, func() { s.expire(name, nar) })
}

func (s *narStore) take(name string) *os.File {
	s.mu.Lock()
	defer s.mu.Unlock()
	nars := s.nars[name]
	if len(nars) == 0 {
		return nil
	}
	s.set(name, nars[1:])
	return nars[0]
}

func (s *narStore) expire(name string, nar *os.File) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for i, other := range s.nars[name] {
		if other == nar {
			s.set(name, append(s.nars[name][:i:i], s.nars[name][i+1:]...))
			nar.Close()
			return
		}
	}
}

func (s *narStore) set(name string, nars []*os.File) {
	if len(nars) == 0 {
		delete(s.nars, name)
		return
	}
	s.nars[name] = nars
}

type server struct {
	celler *url.URL
	nars   narStore
}

// send passes on the login of the client, so this program needs no token.
func (s *server) send(r *http.Request, method, path string, body io.Reader, size int64, header http.Header) error {
	request, err := http.NewRequestWithContext(r.Context(), method, s.celler.JoinPath(path).String(), body)
	if err != nil {
		return err
	}
	request.Header = header
	request.Header.Set("Authorization", r.Header.Get("Authorization"))
	request.ContentLength = size
	response, err := http.DefaultClient.Do(request)
	if err != nil {
		return err
	}
	defer response.Body.Close()
	message, _ := io.ReadAll(io.LimitReader(response.Body, 1024))
	if response.StatusCode != http.StatusOK {
		return fmt.Errorf("Celler returned %s: %s", response.Status, message)
	}
	return nil
}

// checkPush fails if the client can't push, so that it can't fill the disk either.
func (s *server) checkPush(r *http.Request, cache string) error {
	body, err := json.Marshal(map[string]any{"cache": cache, "store_path_hashes": []string{}})
	if err != nil {
		return err
	}
	header := http.Header{"Content-Type": {"application/json"}}
	return s.send(r, http.MethodPost, "_api/v1/get-missing-paths", bytes.NewReader(body), int64(len(body)), header)
}

func (s *server) putNar(w http.ResponseWriter, r *http.Request) {
	cache, name := r.PathValue("cache"), r.PathValue("name")
	if err := s.checkPush(r, cache); err != nil {
		fail(w, r, http.StatusForbidden, err)
		return
	}
	nar, err := os.CreateTemp("", "nar-")
	if err != nil {
		fail(w, r, http.StatusInternalServerError, err)
		return
	}
	// The space is freed once the file is closed, even after a crash.
	os.Remove(nar.Name())
	if _, err := io.Copy(nar, r.Body); err != nil {
		nar.Close()
		fail(w, r, http.StatusInternalServerError, err)
		return
	}
	s.nars.add(cache+"/nar/"+name, nar)
}

func (s *server) putNarInfo(w http.ResponseWriter, r *http.Request) {
	cache := r.PathValue("cache")
	hash, ok := strings.CutSuffix(r.PathValue("name"), ".narinfo")
	if !ok {
		http.NotFound(w, r)
		return
	}
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxNarInfoSize))
	if err != nil {
		fail(w, r, http.StatusBadRequest, err)
		return
	}
	info, err := parseNarInfo(cache, hash, body)
	if err != nil {
		fail(w, r, http.StatusBadRequest, err)
		return
	}
	nar := s.nars.take(cache + "/" + info.url)
	if nar == nil {
		fail(w, r, http.StatusBadRequest, fmt.Errorf("%s was not uploaded", info.url))
		return
	}
	defer nar.Close()
	if err := s.upload(r, info, nar); err != nil {
		fail(w, r, http.StatusBadGateway, err)
		return
	}
	log.Printf("uploaded %s to %s", info.StorePath, cache)
}

func (s *server) upload(r *http.Request, info *narInfo, nar *os.File) error {
	if _, err := nar.Seek(0, io.SeekStart); err != nil {
		return err
	}
	raw, err := decompress(nar, info.compression)
	if err != nil {
		return err
	}
	defer raw.Close()
	preamble, err := json.Marshal(info)
	if err != nil {
		return err
	}
	header := http.Header{"X-Celler-Nar-Info-Preamble-Size": {strconv.Itoa(len(preamble))}}
	body := io.MultiReader(bytes.NewReader(preamble), raw)
	return s.send(r, http.MethodPut, "_api/v1/upload-path", body, int64(len(preamble))+info.NarSize, header)
}

func fail(w http.ResponseWriter, r *http.Request, status int, err error) {
	log.Printf("%s %s: %v", r.Method, r.URL.Path, err)
	http.Error(w, err.Error(), status)
}

func main() {
	celler, err := url.Parse(os.Getenv("CELLER_URL"))
	if err != nil || celler.Host == "" {
		log.Fatal("CELLER_URL has to be the address of Celler")
	}
	s := &server{celler: celler, nars: narStore{nars: map[string][]*os.File{}}}

	// Nix asks which paths are already there.
	reads := &httputil.ReverseProxy{Rewrite: func(r *httputil.ProxyRequest) { r.SetURL(celler) }}

	mux := http.NewServeMux()
	mux.Handle("GET /{cache}/{name}", reads)
	mux.HandleFunc("PUT /{cache}/{name}", s.putNarInfo)
	mux.HandleFunc("PUT /{cache}/nar/{name}", s.putNar)
	// Nix also asks for the NAR before it uploads one. Celler has its own names for them.
	mux.HandleFunc("GET /{cache}/nar/{name}", http.NotFound)
	mux.HandleFunc("GET /{$}", func(http.ResponseWriter, *http.Request) {})

	log.Fatal(http.ListenAndServe(":8080", mux))
}
