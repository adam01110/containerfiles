// Racket loads OpenSSL and SQLite with dlopen, which a static binary can't do. They are
// linked in instead, and these replace musl's stubs to look their functions up by name.
#include <stdlib.h>
#include <string.h>

#define SYMBOL(name) extern char name[];
#include "symbols.h"
#undef SYMBOL

// Sorted by name when it is generated, for bsearch.
static const struct symbol {
	const char *name;
	void *address;
} symbols[] = {
#define SYMBOL(name) {#name, name},
#include "symbols.h"
};

static const char *error;

static int compare(const void *name, const void *symbol) {
	return strcmp(name, ((const struct symbol *)symbol)->name);
}

void *dlopen(const char *file, int mode) {
	(void)mode;
	// Without a name, it opens the program itself.
	if (!file || strstr(file, "libcrypto.so") || strstr(file, "libssl.so") ||
	    strstr(file, "libsqlite3.so"))
		return (void *)symbols;
	error = "library is not linked into this static binary";
	return NULL;
}

void *dlsym(void *handle, const char *name) {
	(void)handle;
	const struct symbol *found = bsearch(name, symbols, sizeof symbols / sizeof *symbols,
	                                     sizeof *symbols, compare);
	if (found)
		return found->address;
	error = "symbol is not linked into this static binary";
	return NULL;
}

int dlclose(void *handle) {
	(void)handle;
	return 0;
}

char *dlerror(void) {
	const char *last = error;
	error = NULL;
	return (char *)last;
}
