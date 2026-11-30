# SPDX-License-Identifier: Apache-2.0
defmodule Bugstack.JSON do
  @moduledoc false
  # A minimal JSON encoder for the event payload, so the SDK has no dependencies.

  @spec encode(term()) :: String.t()
  def encode(value), do: IO.iodata_to_binary(enc(value))

  defp enc(nil), do: "null"
  defp enc(true), do: "true"
  defp enc(false), do: "false"
  defp enc(n) when is_integer(n), do: Integer.to_string(n)
  defp enc(f) when is_float(f), do: :erlang.float_to_binary(f, [:short])
  defp enc(a) when is_atom(a), do: str(Atom.to_string(a))
  defp enc(s) when is_binary(s), do: str(s)

  defp enc(list) when is_list(list) do
    if list != [] and Enum.all?(list, &match?({_, _}, &1)) do
      obj(list)
    else
      ["[", Enum.map_intersperse(list, ",", &enc/1), "]"]
    end
  end

  defp enc(%{} = map), do: obj(Map.to_list(map))
  defp enc(other), do: str(inspect(other))

  defp obj(pairs) do
    ["{", Enum.map_intersperse(pairs, ",", fn {k, v} -> [str(to_string(k)), ":", enc(v)] end), "}"]
  end

  defp str(s) do
    s = if String.valid?(s), do: s, else: :unicode.characters_to_binary(s, :latin1)
    [?", escape(s, ""), ?"]
  end

  defp escape(<<>>, acc), do: acc
  defp escape(<<?", rest::binary>>, acc), do: escape(rest, <<acc::binary, "\\\"">>)
  defp escape(<<?\\, rest::binary>>, acc), do: escape(rest, <<acc::binary, "\\\\">>)
  defp escape(<<?\n, rest::binary>>, acc), do: escape(rest, <<acc::binary, "\\n">>)
  defp escape(<<?\r, rest::binary>>, acc), do: escape(rest, <<acc::binary, "\\r">>)
  defp escape(<<?\t, rest::binary>>, acc), do: escape(rest, <<acc::binary, "\\t">>)

  defp escape(<<c, rest::binary>>, acc) when c < 0x20 do
    hex = c |> Integer.to_string(16) |> String.pad_leading(4, "0") |> String.downcase()
    escape(rest, <<acc::binary, "\\u", hex::binary>>)
  end

  defp escape(<<c::utf8, rest::binary>>, acc), do: escape(rest, <<acc::binary, c::utf8>>)
end
