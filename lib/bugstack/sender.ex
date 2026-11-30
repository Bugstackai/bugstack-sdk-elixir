# SPDX-License-Identifier: Apache-2.0
defmodule Bugstack.Sender do
  @moduledoc false
  # Holds the settings, deduplicates, and sends each event in order. A send never
  # raises into a caller: captures are casts, and every failure is dropped (and
  # logged with `debug: true`).

  use GenServer

  alias Bugstack.{Config, Event, JSON}

  @max_attempts 3

  def start_link(_), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  def config do
    GenServer.call(__MODULE__, :config)
  catch
    :exit, _ -> nil
  end

  def configure(opts), do: GenServer.call(__MODULE__, {:configure, opts})

  def capture(%Event{} = event) do
    case Process.whereis(__MODULE__) do
      nil ->
        :ignored

      pid ->
        {:message_queue_len, len} = Process.info(pid, :message_queue_len)

        if len < :persistent_term.get({__MODULE__, :max_queue}, 100) do
          GenServer.cast(pid, {:capture, event})
          :ok
        else
          :ignored
        end
    end
  end

  def flush(timeout) do
    GenServer.call(__MODULE__, :flush, timeout)
  catch
    :exit, _ -> :timeout
  end

  @impl true
  def init(:ok) do
    opts = Application.get_all_env(:bugstack)
    {:ok, state(opts)}
  end

  # The settings are the application env plus every `configure/1` since, in order.
  defp state(opts) do
    config = Config.load(opts)
    :persistent_term.put({__MODULE__, :max_queue}, config.max_queue)
    :persistent_term.put({__MODULE__, :enabled}, config.enabled)
    %{opts: opts, config: config, last_sent: %{}}
  end

  @impl true
  def handle_call(:config, _from, s), do: {:reply, s.config, s}
  def handle_call(:flush, _from, s), do: {:reply, :ok, s}

  def handle_call({:configure, opts}, _from, s) do
    {:reply, :ok, state(Keyword.merge(s.opts, opts))}
  end

  @impl true
  def handle_cast({:capture, event}, %{config: config} = s) do
    now = System.monotonic_time(:millisecond)

    cond do
      not config.enabled ->
        {:noreply, s}

      recent?(s.last_sent, event.dedup_key, now, config.dedup_window) ->
        log(config, "dropped a repeat of #{event.exception_type} inside the dedup window")
        {:noreply, s}

      true ->
        last_sent = s.last_sent |> prune() |> Map.put(event.dedup_key, now)
        event = if config.release, do: put_in(event.metadata["release"], config.release), else: event

        case hook(config, event) do
          nil -> log(config, "before_send dropped #{event.exception_type}")
          event -> deliver(config, JSON.encode(payload(config, event)))
        end

        {:noreply, %{s | last_sent: last_sent}}
    end
  end

  @doc false
  def payload(config, %Event{} = e) do
    body = [
      {"apiKey", config.api_key},
      {"error",
       [
         {"message", e.message},
         {"name", e.exception_type},
         {"errorType", e.exception_type},
         # No `file` / `function`: ingest turns them into one line-less frame that
         # then stands in for the whole stack. The text names every frame.
         {"stackTrace", e.stack_trace}
       ]},
      {"environment",
       [
         {"language", "elixir"},
         {"languageVersion", System.version()},
         {"framework", config.framework},
         {"frameworkVersion", ""},
         {"os", os()},
         {"sdkVersion", Bugstack.version()},
         {"environment", config.environment}
       ]},
      {"timestamp", DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()}
    ]

    body =
      case e.request do
        %{} = r ->
          req =
            [{"route", r[:route]}, {"method", r[:method]}, {"statusCode", r[:status]}]
            |> Enum.reject(fn {_, v} -> is_nil(v) end)

          body ++ [{"request", req}]

        _ ->
          body
      end

    if map_size(e.metadata) > 0, do: body ++ [{"metadata", Map.to_list(e.metadata)}], else: body
  end

  defp hook(%{before_send: nil}, event), do: event

  defp hook(%{before_send: fun} = config, event) when is_function(fun, 1) do
    fun.(event)
  rescue
    e ->
      log(config, "before_send raised #{inspect(e.__struct__)}; the event was dropped")
      nil
  end

  defp deliver(config, json), do: deliver(config, json, 1, 500)

  defp deliver(config, json, attempt, backoff) do
    result =
      try do
        config.transport.send(json, config)
      rescue
        e -> {:error, e}
      catch
        kind, reason -> {:error, {kind, reason}}
      end

    case result do
      {:ok, status} when status in 200..299 ->
        log(config, "sent (#{status})")

      {:ok, status} when status != 429 and status < 500 ->
        # A 4xx is the server refusing this event (a bad key, a bad payload): retrying cannot help.
        log(config, "refused (#{status}); not retried")

      other ->
        log(config, "attempt #{attempt} failed: #{inspect(other)}")

        if attempt < @max_attempts do
          Process.sleep(backoff)
          deliver(config, json, attempt + 1, backoff * 2)
        end
    end
  end

  defp recent?(last_sent, key, now, window) do
    case Map.get(last_sent, key) do
      nil -> false
      at -> now - at < window
    end
  end

  defp prune(map) when map_size(map) > 1000, do: %{}
  defp prune(map), do: map

  defp os do
    {family, name} = :os.type()
    "#{family}/#{name}"
  end

  defp log(%{debug: true}, message), do: IO.puts(:stderr, "[bugstack] " <> message)
  defp log(_, _), do: :ok
end
