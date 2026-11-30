defmodule Bugstack.PlugTest do
  use ExUnit.Case, async: false
  import Plug.Test

  alias Bugstack.TestTransport

  defmodule NotFound do
    defexception message: "no such order", plug_status: 404
  end

  defmodule Router do
    use Plug.Router
    use Plug.ErrorHandler
    use Bugstack.Plug

    plug :match
    plug :dispatch

    get "/api/orders/:id/total" do
      order = Enum.find([], & &1)
      send_resp(conn, 200, to_string(order.total) <> id)
    end

    get "/api/orders/:id/missing" do
      _ = id
      raise NotFound
    end

    match _ do
      send_resp(conn, 404, "")
    end

    @impl Plug.ErrorHandler
    def handle_errors(conn, %{reason: reason}) do
      send_resp(conn, conn.status, inspect(reason.__struct__))
    end
  end

  setup do
    TestTransport.setup()
    Bugstack.configure(api_key: "bsk_test", transport: TestTransport, framework: "plug", capture_crashes: false, dedup_window: 0)
    on_exit(fn -> Bugstack.configure(api_key: nil) end)
    :ok
  end

  defp sent do
    Bugstack.flush()
    Stream.repeatedly(fn -> receive do {:sent, j} -> j after 0 -> nil end end) |> Enum.take_while(& &1)
  end

  defp call(path) do
    try do
      Router.call(conn(:get, path), Router.init([]))
    rescue
      e -> {:raised, e}
    end
  end

  test "reports a failed request with the route template, and raises on" do
    assert {:raised, _} = call("/api/orders/A-17/total")
    [json] = sent()
    assert json =~ ~s("name":"KeyError")
    assert json =~ ~s("route":"/api/orders/:id/total")
    assert json =~ ~s("method":"GET")
    assert json =~ ~s("statusCode":500)
    assert json =~ ~s("framework":"plug")
    refute json =~ "A-17"
  end

  test "does not report an exception that maps to a 4xx" do
    call("/api/orders/7/missing")
    call("/no/such/route")
    assert sent() == []
  end
end
