defmodule Combat.Game.TankTest do
  use ExUnit.Case, async: true
  alias Combat.Game.Tank

  doctest Combat.Game.Tank

  test "bounds returns size x size rectangle centred on pos" do
    tank = %Tank{id: :p1, pos: {10.0, 20.0}}
    assert Tank.bounds(tank) == %{x: 7.0, y: 17.0, w: 6.0, h: 6.0}
  end

  describe "snapshot/1" do
    setup do
      %{
        tank: %Tank{
          id: :p1,
          pos: {45.449999999999, 35.0},
          dir: 5,
          spin: 0.0
        }
      }
    end

    test "snapshots a tank", %{tank: tank} do
      snapshot = Tank.snapshot(tank)
      assert %{id: "p1", x: 45.45, y: 35.0, dir: 5, spinning: false} = snapshot
    end

    test "snapshots a spinning tank", %{tank: tank} do
      tank = %{tank | spin: 0.3}
      assert %{id: "p1", x: 45.45, y: 35.0, dir: 5, spinning: true} = Tank.snapshot(tank)
    end
  end
end
