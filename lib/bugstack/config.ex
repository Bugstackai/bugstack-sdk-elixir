# SPDX-License-Identifier: Apache-2.0
defmodule Bugstack.Config do
  @moduledoc false
  # The settings, from `config :bugstack, ...` and the BUGSTACK_* environment.

  @default_endpoint "https://dashboard.bugstack.ai/api/ingest/sdk"

  defstruct api_key: nil,
            endpoint: @default_endpoint,
            environment: "production",
            release: nil,
            enabled: true,
            debug: false,
            capture_crashes: true,
            timeout: 5_000,
            max_queue: 100,
            dedup_window: 60_000,
            before_send: nil,
            transport: Bugstack.HTTP,
            framework: ""

  def default_endpoint, do: @default_endpoint

  @spec load(keyword(), (String.t() -> String.t() | nil)) :: %__MODULE__{}
  def load(opts \\ Application.get_all_env(:bugstack), env \\ &System.get_env/1) do
    get = fn key, var, default ->
      case Keyword.get(opts, key) do
        v when is_binary(v) and v != "" -> String.trim(v)
        _ -> present(env.(var)) || default
      end
    end

    api_key = get.(:api_key, "BUGSTACK_API_KEY", nil)

    %__MODULE__{
      api_key: api_key,
      endpoint: get.(:endpoint, "BUGSTACK_ENDPOINT", @default_endpoint),
      environment: get.(:environment, "BUGSTACK_ENVIRONMENT", "production"),
      release: get.(:release, "BUGSTACK_RELEASE", nil),
      enabled: Keyword.get(opts, :enabled, true) != false and api_key != nil,
      debug: Keyword.get(opts, :debug, false) == true,
      capture_crashes: Keyword.get(opts, :capture_crashes, true) != false,
      timeout: Keyword.get(opts, :timeout, 5_000),
      max_queue: Keyword.get(opts, :max_queue, 100),
      dedup_window: Keyword.get(opts, :dedup_window, 60_000),
      before_send: Keyword.get(opts, :before_send),
      transport: Keyword.get(opts, :transport, Bugstack.HTTP),
      framework: Keyword.get(opts, :framework, "")
    }
  end

  defp present(nil), do: nil

  defp present(v) do
    case String.trim(v) do
      "" -> nil
      s -> s
    end
  end
end
