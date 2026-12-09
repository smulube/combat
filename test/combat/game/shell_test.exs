defmodule Combat.Game.ShellTest do
  use ExUnit.Case, async: true
  alias Combat.Game.Shell
  doctest Combat.Game.Shell

  describe "snapshot/1" do
    setup do
      %{shell: %Shell{id: 2, owner: :p2, pos: {23.2799999, 12.9999}, vel: {45.0, 45.0}, ttl: 0.9}}
    end

    test "snapshots a shell", %{shell: shell} do
      snapshot = Shell.snapshot(shell)
      assert %{id: 2, x: 23.28, y: 13.0} = snapshot
    end
  end
end
