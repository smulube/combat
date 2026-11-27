defmodule Combat.Game.WeaponsTest do
  use ExUnit.Case, async: true

  alias Combat.Game
  alias Combat.Game.{Arenas, Input, State, Shell, Tank, Weapons}
  import Combat.GameHelpers

  doctest Combat.Game.Weapons

  describe "fire_shells/1" do
    setup do
      state =
        Arenas.open_field()
        |> Game.new()
        |> Game.start()

      %{state: state}
    end

    test "on a ready tank fires one shell and adds an event", %{state: state} do
      state =
        state
        |> Game.set_input(:p1, %Input{fire: true})
        |> Weapons.fire_shells()

      assert %State{
               tanks: %{
                 p1: %Tank{reload: 0.5}
               },
               shells: [
                 %Shell{
                   id: 1,
                   owner: :p1,
                   pos: {29.0, 45.0},
                   vel: {80.0, +0.0},
                   ttl: 1.5
                 }
               ],
               next_id: 2,
               events: [%{type: :fire, by: :p1}]
             } = state
    end

    test "leaves state unchanged if fire not pressed", %{state: state} do
      new_state =
        state
        |> Game.set_input(:p1, %Input{fire: false})
        |> Weapons.fire_shells()

      assert new_state == state
    end

    test "reload > 0 prevents shell from being fired", %{state: state} do
      state =
        state
        |> update_tank(:p1, reload: 0.3)
        |> Game.set_input(:p1, %Input{fire: true})
        |> Weapons.fire_shells()

      assert %State{tanks: %{p1: %Tank{reload: 0.3}}, shells: [], next_id: 1, events: []} = state
    end

    test "spin > 0 prevents shell from being fired", %{state: state} do
      state =
        state
        |> update_tank(:p1, spin: 0.3)
        |> Game.set_input(:p1, %Input{fire: true})
        |> Weapons.fire_shells()

      assert %State{tanks: %{p1: %Tank{spin: 0.3}}, shells: [], next_id: 1, events: []} = state
    end

    test "a second shell cannot be fired while one is in flight", %{state: state} do
      state =
        state
        |> Game.set_input(:p1, %Input{fire: true})
        |> Weapons.fire_shells()
        # force reload back to 0
        |> update_tank(:p1, reload: 0.0)
        # fire again
        |> Weapons.fire_shells()

      assert %State{
               shells: [
                 %Shell{
                   id: 1,
                   owner: :p1,
                   pos: {29.0, 45.0},
                   vel: {80.0, +0.0},
                   ttl: 1.5
                 }
               ],
               next_id: 2,
               events: [%{type: :fire, by: :p1}]
             } = state
    end

    test "both tanks can fire at the same tick adding two events", %{state: state} do
      state =
        state
        |> Game.set_input(:p1, %Input{fire: true})
        |> Game.set_input(:p2, %Input{fire: true})
        |> Weapons.fire_shells()

      assert state.shells |> Enum.map(&{&1.id, &1.owner}) |> Enum.sort() == [{1, :p1}, {2, :p2}]

      assert %State{
               events: [
                 %{type: :fire, by: :p1},
                 %{type: :fire, by: :p2}
               ],
               next_id: 3
             } = state
    end
  end
end
