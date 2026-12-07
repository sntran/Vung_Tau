defmodule BoidsNumbers.MixProject do
  use Mix.Project

  # Plan 0032, R3: the numbers of the library boids for the unit tests of
  # its port in scripts/boids/. Run it with tools/boids/numbers.sh.
  def project do
    [app: :boids_numbers, version: "0.1.0", language: :erlang, deps: deps()]
  end

  def application do
    [mod: {:boids_numbers, []}, extra_applications: [:kernel, :stdlib]]
  end

  # The commit of boids that the port follows. Change it and the port
  # together.
  defp deps do
    [{:boids, git: "https://github.com/sntran/boids", ref: "e0f78a65c7715cfc21866498f07d5dab5b6744c7"}]
  end
end
