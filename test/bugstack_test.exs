defmodule BugstackTest do
  use ExUnit.Case, async: false

  alias Bugstack.{Config, Event, TestTransport}

  setup do
    TestTransport.setup()
    Bugstack.configure(api_key: "bsk_test", transport: TestTransport, environment: "test", release: nil, before_send: nil, dedup_window: 60_000)
    on_exit(fn -> Bugstack.configure(api_key: nil) end)
    :ok
  end

  defp sent do
    Bugstack.flush()

    Stream.repeatedly(fn ->
      receive do
        {:sent, json} -> json
      after
        0 -> nil
      end
    end)
    |> Enum.take_while(& &1)
  end

  defp thrown do
    String.to_integer(" 3")
  rescue
    e -> {e, __STACKTRACE__}
  end

  test "sends the error in the ingest shape, with the request" do
    Bugstack.configure(release: "abc123")
    {e, st} = thrown()
    assert :ok = Bugstack.capture_exception(e, stacktrace: st, request: %{route: "/api/orders/:id", method: "GET", status: 500})
    [json] = sent()
    assert json =~ ~s("name":"ArgumentError")
    assert json =~ ~s|"stackTrace":"** (ArgumentError) errors were found at the given arguments:|
    assert json =~ "test/bugstack_test.exs:"
    assert json =~ ~s("language":"elixir")
    assert json =~ ~s("environment":"test")
    assert json =~ ~s("request":{"route":"/api/orders/:id","method":"GET","statusCode":500})
    assert json =~ ~s("metadata":{"release":"abc123"})
    refute json =~ ~s("file":)
    refute json =~ ~s("function":)
  end

  test "a frame never carries argument values" do
    defmodule Money do
      def cents(amount) when is_integer(amount), do: amount
    end

    {e, st} =
      try do
        apply(Money, :cents, ["hunter2-password"])
      rescue
        e -> {e, __STACKTRACE__}
      end

    event = Event.from_exception(e, st)
    refute event.stack_trace =~ "hunter2"
    refute event.message =~ "hunter2"
    assert event.stack_trace =~ "BugstackTest.Money.cents/1"
  end

  test "does nothing without an API key" do
    Bugstack.configure(api_key: nil)
    refute Bugstack.enabled?()
    assert :ignored = Bugstack.capture_message("E", "m")
    assert sent() == []
  end

  test "reads the key and settings from the environment" do
    env = %{"BUGSTACK_API_KEY" => "bsk_env", "BUGSTACK_ENVIRONMENT" => "dev", "BUGSTACK_RELEASE" => "r1", "BUGSTACK_ENDPOINT" => "http://localhost:9/x"}
    c = Config.load([], &Map.get(env, &1))
    assert c.enabled and c.api_key == "bsk_env" and c.environment == "dev" and c.release == "r1" and c.endpoint == "http://localhost:9/x"
  end

  test "sends a repeat once inside the dedup window" do
    Bugstack.capture_message("E", "same")
    Bugstack.capture_message("E", "same")
    assert length(sent()) == 1
  end

  test "before_send can edit or drop" do
    Bugstack.configure(before_send: fn e -> if e.message =~ "drop", do: nil, else: %{e | message: "scrubbed", metadata: Map.put(e.metadata, "tenant", "t-1")} end)
    Bugstack.capture_message("E", "please drop me")
    Bugstack.capture_message("E", "card 4111")
    [json] = sent()
    assert json =~ ~s("message":"scrubbed") and json =~ ~s("tenant":"t-1")
  end

  test "retries a server error and gives up on a refusal" do
    TestTransport.setup([503, 202])
    Bugstack.capture_message("E", "retry me")
    assert length(sent()) == 2
    TestTransport.setup([401])
    Bugstack.capture_message("E", "refused")
    assert length(sent()) == 1
  end

  test "a crashed process is reported" do
    Bugstack.configure(capture_crashes: true)
    {:ok, pid} = Task.start(fn -> raise RuntimeError, "worker died" end)
    ref = Process.monitor(pid)
    assert_receive {:DOWN, ^ref, :process, _, _}, 2_000
    Process.sleep(100)
    [json] = sent()
    assert json =~ ~s("name":"RuntimeError") and json =~ "worker died"
  end

  test "JSON escapes what it must" do
    assert Bugstack.JSON.encode("a\"b\\c\n\td" <> <<1>>) == ~s("a\\"b\\\\c\\n\\td\\u0001")
    assert Bugstack.JSON.encode([{"n", 3}, {"ok", true}, {"none", nil}]) == ~s({"n":3,"ok":true,"none":null})
  end
end
