# SPDX-License-Identifier: Apache-2.0
defmodule Bugstack.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    result = Supervisor.start_link([Bugstack.Sender], strategy: :one_for_one, name: Bugstack.Supervisor)

    with {:ok, _} <- result do
      config = Bugstack.Sender.config()
      if config && config.enabled && config.capture_crashes, do: Bugstack.LoggerHandler.attach()
    end

    result
  end

  @impl true
  def stop(_state) do
    Bugstack.LoggerHandler.detach()
    :ok
  end
end
