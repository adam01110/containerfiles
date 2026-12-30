;; Replaces src/page-captcha.rkt, which draws with Cairo and Pango. It loads them at
;; startup even if the captcha is off, and they aren't in this image.
#lang racket/base
(require (only-in web-server/dispatchers/dispatch next-dispatcher)
         "config.rkt")

(provide page-captcha
         page-captcha-image
         page-captcha-verify)

(when (config-true? 'captcha::enabled)
  (raise-user-error "captcha::enabled is not supported by this image"))

(define (page-captcha _req)
  (next-dispatcher))
(define page-captcha-image page-captcha)
(define page-captcha-verify page-captcha)
