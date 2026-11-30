# Bugstack Elixir SDK

Reports your Elixir application's errors to [Bugstack](https://bugstack.ai),
which finds the cause in your repository and opens a pull request with the fix.

```elixir
def deps do
  [{:bugstack, "~> 1.0"}]
end
```

No dependencies (it sends with OTP's own `:httpc`); Elixir 1.15 or later. Set
`BUGSTACK_API_KEY` in the environment. The SDK starts with your application,
and processes that crash are reported on their own.

## Plug and Phoenix

```elixir
defmodule MyApp.Router do
  use Plug.Router
  use Plug.ErrorHandler   # if you have one
  use Bugstack.Plug
  # ...
end
```

In Phoenix, add `use Bugstack.Plug` to your endpoint. It wraps `call/2` outside
everything else in the module, so an exception reaches it after your error
handler has answered. It is reported when its `Plug.Exception` status is a 5xx,
with the route template that matched (`/api/orders/:id`), which Bugstack uses to
find the code that handled it, and then raised on unchanged. An exception that
maps to a 4xx (`Phoenix.Router.NoRouteError`, `Ecto.NoResultsError`) is not
reported.

## Anywhere

```elixir
try do
  import_orders(file)
rescue
  e ->
    Bugstack.capture_exception(e, stacktrace: __STACKTRACE__)
    reraise e, __STACKTRACE__
end

Bugstack.capture_message("CarrierTimeout", "no answer from the carrier in 30 s")
```

## Configuration

```elixir
config :bugstack,
  api_key: System.get_env("BUGSTACK_API_KEY"),
  release: System.get_env("GIT_SHA")
```

| Key | Default | |
|---|---|---|
| `:api_key` | `BUGSTACK_API_KEY` | Without a key nothing is sent and the app runs as before. |
| `:environment` | `BUGSTACK_ENVIRONMENT`, else `"production"` | |
| `:release` | `BUGSTACK_RELEASE` | The deployed version, e.g. a git SHA. |
| `:endpoint` | `BUGSTACK_ENDPOINT`, else Bugstack's | |
| `:capture_crashes` | `true` | Report processes that crash (an Erlang `:logger` handler). |
| `:before_send` | none | `fn event -> event \| nil end`: change an event, or drop it. |
| `:debug` | `false` | Log what is sent, and why anything is dropped, to stderr. |

## How it sends

Each event carries the message, the exception's module, the stacktrace as
Elixir formats it, and the route, method and status, POSTed by one process
under the SDK's supervisor with your key in the `X-BugStack-API-Key` header,
the server's certificate verified. Each frame is written with its arity only:
a frame can carry the call's arguments (a `FunctionClauseError` does), and
arguments can hold passwords or personal data. A 5xx, a 429 or a network error
is retried twice; a 4xx is not. The same error is sent once a minute. Nothing it
does raises into your application.

## License

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
