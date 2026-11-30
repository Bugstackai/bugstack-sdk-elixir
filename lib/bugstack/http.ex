# SPDX-License-Identifier: Apache-2.0
defmodule Bugstack.HTTP do
  @moduledoc """
  The transport: POSTs a payload to the ingest endpoint with the project's API key,
  through OTP's own `:httpc`, verifying the server's certificate. A test can replace
  it with any module that has `send/2` (see `config :bugstack, transport: ...`).
  """

  @callback send(json :: String.t(), config :: struct()) :: {:ok, pos_integer()} | {:error, term()}

  @spec send(String.t(), struct()) :: {:ok, pos_integer()} | {:error, term()}
  def send(json, config) do
    headers = [
      {~c"x-bugstack-api-key", String.to_charlist(config.api_key || "")},
      {~c"x-bugstack-sdk-version", String.to_charlist(Bugstack.version())},
      {~c"user-agent", String.to_charlist("bugstack-elixir/" <> Bugstack.version())}
    ]

    request = {String.to_charlist(config.endpoint), headers, ~c"application/json", json}
    http_opts = [timeout: config.timeout, connect_timeout: config.timeout] ++ ssl(config.endpoint)

    case :httpc.request(:post, request, http_opts, body_format: :binary) do
      {:ok, {{_, status, _}, _headers, _body}} -> {:ok, status}
      {:error, reason} -> {:error, reason}
    end
  end

  defp ssl("https://" <> _) do
    [
      ssl: [
        verify: :verify_peer,
        cacerts: :public_key.cacerts_get(),
        customize_hostname_check: [match_fun: :public_key.pkix_verify_hostname_match_fun(:https)]
      ]
    ]
  end

  defp ssl(_), do: []
end
