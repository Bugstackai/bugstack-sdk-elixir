defmodule Bugstack.MixProject do
  use Mix.Project

  @version "1.0.0"
  @source "https://github.com/Bugstackai/bugstack-sdk-elixir"

  def project do
    [
      app: :bugstack,
      version: @version,
      elixir: "~> 1.15",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description:
        "Reports your Elixir application's errors to Bugstack, which finds the cause and opens a pull request with the fix.",
      package: [
        licenses: ["Apache-2.0"],
        links: %{"Bugstack" => "https://bugstack.ai", "Source" => @source},
        files: ~w(lib mix.exs README.md CHANGELOG.md LICENSE NOTICE)
      ],
      source_url: @source
    ]
  end

  def application do
    [
      mod: {Bugstack.Application, []},
      extra_applications: [:logger, :inets, :ssl, :public_key]
    ]
  end

  defp deps do
    [
      # Optional: Bugstack.Plug is compiled only when the application uses Plug.
      {:plug, "~> 1.14", optional: true}
    ]
  end
end
