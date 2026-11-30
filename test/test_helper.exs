defmodule Bugstack.TestTransport do
  @moduledoc false
  # Forwards each payload to the test process, answering scripted statuses.

  def setup(statuses \\ [202]) do
    :persistent_term.put({__MODULE__, :pid}, self())
    :persistent_term.put({__MODULE__, :statuses}, :counters.new(1, []))
    :persistent_term.put({__MODULE__, :script}, statuses)
  end

  def send(json, _config) do
    pid = :persistent_term.get({__MODULE__, :pid})
    counter = :persistent_term.get({__MODULE__, :statuses})
    script = :persistent_term.get({__MODULE__, :script})
    n = :counters.get(counter, 1)
    :counters.add(counter, 1, 1)
    Kernel.send(pid, {:sent, json})
    {:ok, Enum.at(script, min(n, length(script) - 1))}
  end
end

ExUnit.start()
