# Changelog

## 1.0.0

First release.

- `Bugstack.capture_exception/2` (with `:stacktrace`, `:request`, `:metadata`),
  `capture_message/3`, `flush/1`; an OTP application whose sender process
  deduplicates (the same error once a minute), applies `:before_send`, and
  retries 5xx, 429 and network errors through OTP's `:httpc` with certificate
  verification. No dependencies; Elixir 1.15 or later.
- Frames are written with their arity only, never the call's arguments.
- `Bugstack.LoggerHandler`: processes that crash are reported (an Erlang
  `:logger` handler on crash reports); an exception the Plug integration already
  reported is not sent twice.
- `Bugstack.Plug`: `use Bugstack.Plug` in a `Plug.Router` or a Phoenix endpoint
  reports an exception whose `Plug.Exception` status is a 5xx, with the matched
  route template, and raises it on unchanged.

Replaces the unreleased 0.1.0 work, which is kept in this repository's history.
