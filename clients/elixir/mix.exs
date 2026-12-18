defmodule Eigen.MixProject do
  use Mix.Project

  def project do
    [
      app: :eigen,
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: [],
      # `mix escript.build` produces ./eigen (the documented CLI command).
      escript: [main_module: EigenCli, name: "eigen"]
    ]
  end

  def application do
    [
      extra_applications: []
    ]
  end
end
