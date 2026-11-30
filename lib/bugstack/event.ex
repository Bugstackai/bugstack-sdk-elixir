# SPDX-License-Identifier: Apache-2.0
defmodule Bugstack.Event do
  @moduledoc """
  One error as it will be sent. A `:before_send` function receives it and may change
  `:message` or `:metadata`, or return `nil` to drop it.

  `:request` is `%{route: "/api/orders/:id", method: "GET", status: 500}`: the route
  TEMPLATE the router matched, never the URL. Bugstack uses it to find the code that
  handled the request, and a URL with ids in it would split one bug into many.
  """

  @max_message 16_000
  @max_stack 128_000

  defstruct [:exception_type, :message, :stack_trace, :request, :dedup_key, metadata: %{}]

  @type t :: %__MODULE__{
          exception_type: String.t(),
          message: String.t(),
          stack_trace: String.t(),
          request: map() | nil,
          dedup_key: String.t(),
          metadata: map()
        }

  @doc """
  An exception with its stacktrace. Frames are written with their arity only: a
  frame can carry the call's arguments (a `FunctionClauseError` does), and arguments
  can hold passwords, tokens or personal data.
  """
  @spec from_exception(Exception.t(), Exception.stacktrace()) :: t()
  def from_exception(exception, stacktrace) do
    type = inspect(exception.__struct__)
    message = safe_message(exception)
    message = if message == "", do: type, else: message
    stacktrace = Enum.map(stacktrace || [], &without_args/1)
    frames = if stacktrace == [], do: "", else: "\n" <> Exception.format_stacktrace(stacktrace)

    %__MODULE__{
      exception_type: type,
      message: cap(message, @max_message),
      stack_trace: cap("** (#{type}) #{message}" <> frames, @max_stack),
      dedup_key: type <> "|" <> top(stacktrace)
    }
  end

  @doc "An error you describe yourself: its kind and message."
  @spec new(String.t(), String.t()) :: t()
  def new(kind, message) do
    message = if message in [nil, ""], do: kind, else: message

    %__MODULE__{
      exception_type: kind,
      message: cap(message, @max_message),
      stack_trace: "** (#{kind}) #{message}",
      dedup_key: kind <> "|" <> message
    }
  end

  defp safe_message(exception) do
    Exception.message(exception)
  rescue
    _ -> ""
  end

  defp without_args({mod, fun, args, loc}) when is_list(args), do: {mod, fun, length(args), loc}
  defp without_args(entry), do: entry

  defp top([{mod, fun, arity, loc} | _]) when is_atom(mod),
    do: "#{inspect(mod)}.#{fun}/#{arity}:#{loc[:line]}"

  defp top([entry | _]), do: inspect(entry)
  defp top(_), do: ""

  defp cap(s, max) when byte_size(s) <= max, do: s

  defp cap(s, max) do
    <<head::binary-size(max), _::binary>> = s
    if String.valid?(head), do: head, else: String.slice(head, 0, max - 4)
  end
end
