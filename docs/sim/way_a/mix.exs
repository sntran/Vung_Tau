defmodule Town.MixProject do
  use Mix.Project

  # The test of plan 0032, D2 (way A): a small Erlang program with boids as
  # its only dependency.
  def project do
    [app: :town, version: "0.1.0", language: :erlang, erlc_options: [:debug_info], deps: deps()]
  end

  def application do
    [mod: {:town_app, []}, extra_applications: [:kernel, :stdlib]]
  end

  defp deps do
    [{:boids, git: "https://github.com/sntran/boids", ref: "e0f78a65c7715cfc21866498f07d5dab5b6744c7"}]
  end
end
