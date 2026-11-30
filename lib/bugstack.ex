# SPDX-License-Identifier: Apache-2.0
defmodule Bugstack do
  @moduledoc """
  Reports your Elixir application's errors to [Bugstack](https://bugstack.ai), which
  finds the cause in your repository and opens a pull request with the fix.

      try do
        risky()
      rescue
        e -> Bugstack.capture_exception(e, stacktrace: __STACKTRACE__); reraise e, __STACKTRACE__
      end

  The SDK starts with your application. Processes that crash are reported on their
  own, and `use Bugstack.Plug` reports failed requests with their route. Every
  function is safe to call without an API key: it does nothing.
  """

  alias Bugstack.{Event, Sender}

  @version Mix.Project.config()[:version]

  @doc "The SDK's own version."
  def version, do: @version

  @doc """
  Report an exception. Options: `:stacktrace` (pass `__STACKTRACE__`), `:request`
  (`%{route: ..., method: ..., status: ...}`), `:metadata` (a map).
  Returns `:ok` when queued, `:ignored` when disabled or dropped.
  """
  @spec capture_exception(Exception.t(), keyword()) :: :ok | :ignored
  def capture_exception(exception, opts \\ []) do
    if enabled?() and is_exception(exception) do
      exception
      |> Event.from_exception(Keyword.get(opts, :stacktrace, []))
      |> with_opts(opts)
      |> Sender.capture()
    else
      :ignored
    end
  end

  @doc "Report an error you describe yourself: its kind and message. Same options."
  @spec capture_message(String.t(), String.t(), keyword()) :: :ok | :ignored
  def capture_message(kind, message, opts \\ []) do
    if enabled?(), do: kind |> Event.new(message) |> with_opts(opts) |> Sender.capture(), else: :ignored
  end

  @doc "Wait until everything queued so far has been sent (or given up on)."
  @spec flush(timeout()) :: :ok | :timeout
  def flush(timeout \\ 5_000), do: Sender.flush(timeout)

  @doc "True when an API key is configured and reporting is enabled."
  @spec enabled?() :: boolean()
  def enabled?, do: :persistent_term.get({Sender, :enabled}, false)

  @doc false
  # Replace settings at runtime (tests, or apps that read their key late).
  def configure(opts) do
    :ok = Sender.configure(opts)
    config = Sender.config()

    if config.enabled and config.capture_crashes,
      do: Bugstack.LoggerHandler.attach(),
      else: Bugstack.LoggerHandler.detach()

    :ok
  end

  defp with_opts(event, opts) do
    event
    |> Map.put(:request, Keyword.get(opts, :request))
    |> Map.update!(:metadata, &Map.merge(&1, Keyword.get(opts, :metadata, %{})))
  end
end
