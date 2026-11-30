# SPDX-License-Identifier: Apache-2.0
defmodule Bugstack.LoggerHandler do
  @moduledoc """
  Reports a process that crashed: an Erlang `:logger` handler that picks up the
  crash reports OTP and Elixir log (`crash_reason`), so a GenServer, a Task or a
  request process that dies with an exception reaches Bugstack without code of
  yours. An exception `Bugstack.Plug` already reported in this process is not sent
  twice.
  """

  @id :bugstack

  @doc false
  def attach do
    case :logger.add_handler(@id, __MODULE__, %{level: :error}) do
      :ok -> :ok
      {:error, {:already_exist, _}} -> :ok
      other -> other
    end
  end

  @doc false
  def detach, do: :logger.remove_handler(@id)

  # :logger handler callback. Runs in the process that logged; must never raise.
  @doc false
  def log(%{meta: meta}, _config) do
    case meta do
      %{crash_reason: {exception, stacktrace}} when is_exception(exception) and is_list(stacktrace) ->
        unless Process.get({Bugstack, :reported}) == exception do
          Bugstack.capture_exception(exception, stacktrace: stacktrace)
        end

      _ ->
        :ok
    end
  rescue
    _ -> :ok
  end
end
