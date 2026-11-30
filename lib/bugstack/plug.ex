# SPDX-License-Identifier: Apache-2.0
if Code.ensure_loaded?(Plug) do
  defmodule Bugstack.Plug do
    @moduledoc """
    Reports a request that fails, for a `Plug.Router` or a Phoenix endpoint:

        defmodule MyApp.Router do
          use Plug.Router
          use Plug.ErrorHandler   # if you have one
          use Bugstack.Plug
          ...
        end

    It wraps `call/2` outside everything the module defines, so an exception reaches
    it after your error handler has answered. It is reported when its
    `Plug.Exception` status is a 5xx, with the route template that matched
    (`/api/orders/:id`), and raised on unchanged; an exception that maps to a 4xx
    (`NoRouteError`, `Ecto.NoResultsError`) is not reported.
    """

    defmacro __using__(_opts) do
      quote do
        @before_compile Bugstack.Plug
      end
    end

    defmacro __before_compile__(_env) do
      quote do
        defoverridable call: 2

        def call(conn, opts) do
          try do
            super(conn, opts)
          rescue
            e ->
              Bugstack.Plug.report(conn, e, __STACKTRACE__)
              reraise e, __STACKTRACE__
          end
        end
      end
    end

    @doc false
    def report(conn, error, stacktrace) do
      {conn, exception, stacktrace} = unwrap(conn, error, stacktrace)
      status = Plug.Exception.status(exception)

      if status >= 500 and is_exception(exception) do
        Process.put({Bugstack, :reported}, exception)

        Bugstack.capture_exception(exception,
          stacktrace: stacktrace,
          request: %{route: route(conn), method: conn.method, status: status}
        )
      end

      :ok
    rescue
      _ -> :ok
    end

    # Plug.Router hands errors on wrapped, with the conn that was routed and the RAW
    # reason (`{:badkey, :total, nil}` for `nil.total`), which becomes an exception here.
    defp unwrap(_conn, %Plug.Conn.WrapperError{conn: conn, kind: kind, reason: reason, stack: stack}, _),
      do: {conn, Exception.normalize(kind, reason, stack), stack}

    defp unwrap(conn, error, stacktrace), do: {conn, error, stacktrace}

    @doc false
    def route(conn) do
      case conn.private do
        %{plug_route: {route, _}} when is_binary(route) ->
          route

        %{phoenix_router: router} ->
          phoenix_route(router, conn)

        _ ->
          nil
      end
    end

    defp phoenix_route(router, conn) do
      if Code.ensure_loaded?(Phoenix.Router) and function_exported?(Phoenix.Router, :route_info, 4) do
        case apply(Phoenix.Router, :route_info, [router, conn.method, conn.request_path, conn.host]) do
          %{route: route} -> route
          _ -> nil
        end
      end
    end
  end
end
