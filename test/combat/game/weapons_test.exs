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

  describe "move_shells/2" do
    setup do
      state =
        Arenas.open_field()
        |> Game.new()
        |> Game.start()

      %{state: state}
    end

    test "updates shell position as expected", %{state: state} do
      state =
        %{
          state
          | shells: [%Shell{id: 1, owner: :p1, pos: {50.0, 50.0}, vel: {80.0, +0.0}, ttl: 1.5}]
        }
        |> Weapons.move_shells(0.5)

      assert [%Shell{id: 1, owner: :p1, pos: {90.0, 50.0}, vel: {80.0, +0.0}}] = state.shells
    end

    test "updates multiple shells positions as expected", %{state: state} do
      state =
        %{
          state
          | shells: [
              %Shell{id: 1, owner: :p1, pos: {50.0, 50.0}, vel: {+0.0, 80.0}, ttl: 1.5},
              %Shell{
                id: 2,
                owner: :p2,
                pos: {100.0, 50.0},
                vel: {-40.0, 30.0},
                ttl: 1.5
              }
            ]
        }
        |> Weapons.move_shells(0.5)

      assert [
               %Shell{id: 1, owner: :p1, pos: {50.0, 90.0}, vel: {+0.0, 80.0}},
               %Shell{id: 2, owner: :p2, pos: {80.0, 65.0}, vel: {-40.0, 30.0}}
             ] = state.shells
    end
  end

  describe "resolve_shell_walls/1" do
    setup do
      state =
        Arenas.open_field()
        |> Game.new()
        |> Game.start()

      top_wall = Enum.find(state.arena.walls, fn wall -> wall.y == 0.0 end)

      %{state: state, top_wall: top_wall}
    end

    test "a shell in open space is not removed", %{state: state} do
      state =
        %{
          state
          | shells: [%Shell{id: 1, owner: :p1, pos: {50.0, 50.0}, vel: {80.0, +0.0}, ttl: 1.5}]
        }
        |> Weapons.resolve_shell_walls()

      assert [%Shell{id: 1, owner: :p1, pos: {50.0, 50.0}, vel: {80.0, +0.0}}] = state.shells
    end

    test "a shell overlapping a wall is removed", %{state: state} do
      state =
        %{
          state
          | shells: [%Shell{id: 1, owner: :p1, pos: {1.0, 50.0}, vel: {80.0, +0.0}, ttl: 1.5}]
        }
        |> Weapons.resolve_shell_walls()

      assert [] = state.shells
    end

    test "a shell just touching the top wall is not removed", %{
      state: state,
      top_wall: top_wall
    } do
      shell_y = top_wall.y + top_wall.h + Shell.size() / 2.0
      shell_x = top_wall.x + top_wall.w / 2.0

      shell = %Shell{id: 1, owner: :p1, pos: {shell_x, shell_y}, vel: {80.0, +0.0}, ttl: 1.5}

      state =
        %{state | shells: [shell]}
        |> Weapons.resolve_shell_walls()

      assert [%Shell{id: 1}] = state.shells
    end

    test "a shell just colliding with the top wall is removed", %{
      state: state,
      top_wall: top_wall
    } do
      # this y height positions the shell just inside the top wall
      shell_y = top_wall.y + top_wall.h + Shell.size() / 2.0 - 0.01
      shell_x = top_wall.x + top_wall.w / 2.0

      shell = %Shell{id: 1, owner: :p1, pos: {shell_x, shell_y}, vel: {80.0, +0.0}, ttl: 1.5}

      state =
        %{state | shells: [shell]}
        |> Weapons.resolve_shell_walls()

      assert [] = state.shells
    end

    test "handles multiple shells - only removing the colliding one", %{
      state: state,
      top_wall: top_wall
    } do
      touching_shell_y = top_wall.y + top_wall.h + Shell.size() / 2.0
      colliding_shell_y = top_wall.y + top_wall.h + Shell.size() / 2.0 - 0.01

      shell_x = top_wall.x + top_wall.w / 2.0

      colliding_shell = %Shell{
        id: 1,
        owner: :p1,
        pos: {shell_x, colliding_shell_y},
        vel: {80.0, +0.0},
        ttl: 1.5
      }

      touching_shell = %Shell{
        id: 2,
        owner: :p2,
        pos: {shell_x, touching_shell_y},
        vel: {80.0, +0.0},
        ttl: 1.5
      }

      state =
        %{state | shells: [touching_shell, colliding_shell]}
        |> Weapons.resolve_shell_walls()

      assert [%Shell{id: 2, owner: :p2}] = state.shells
    end
  end

  describe "resolve_shell_hits/1" do
    setup do
      state =
        Arenas.open_field()
        |> Game.new()
        |> Game.start()

      %{state: state, victim: state.tanks.p1, shooter: state.tanks.p2}
    end

    test "shell hitting an enemy tank scores and is removed", %{state: state, victim: victim} do
      shell_p1 = %Shell{
        id: 1,
        owner: :p1,
        pos: {80.0, 75.0},
        vel: {80.0, 0.0},
        ttl: Shell.lifetime()
      }

      shell_p2 = %Shell{
        id: 2,
        owner: :p2,
        pos: victim.pos,
        vel: {80.0, 0.0},
        ttl: Shell.lifetime()
      }

      spin_time = Tank.spin_time()

      assert %State{
               shells: [^shell_p1],
               scores: %{p2: 1, p1: 0},
               tanks: %{p1: %Tank{spin: ^spin_time}, p2: %Tank{spin: +0.0}},
               events: [%{type: :hit, by: :p2, victim: :p1}]
             } =
               %{state | shells: [shell_p2, shell_p1]} |> Weapons.resolve_shell_hits()
    end

    test "shell overlapping self does nothing and is not removed", %{
      state: state,
      shooter: shooter
    } do
      shell = %Shell{
        id: 1,
        owner: :p2,
        pos: shooter.pos,
        vel: {80.0, 0.0},
        ttl: Shell.lifetime()
      }

      assert %State{
               shells: [^shell],
               scores: %{p2: 0, p1: 0},
               tanks: %{p1: %Tank{spin: +0.0}, p2: %Tank{spin: +0.0}},
               events: []
             } =
               %{state | shells: [shell]} |> Weapons.resolve_shell_hits()
    end

    test "shell overlapping an already spinning victim does nothing", %{
      state: state,
      victim: victim
    } do
      shell = %Shell{
        id: 1,
        owner: :p2,
        pos: victim.pos,
        vel: {80.0, 0.0},
        ttl: Shell.lifetime()
      }

      assert %State{
               shells: [^shell],
               scores: %{p2: 0, p1: 0},
               tanks: %{p1: %Tank{spin: 0.3}, p2: %Tank{spin: +0.0}},
               events: []
             } =
               %{state | shells: [shell]}
               |> update_tank(:p1, spin: 0.3)
               |> Weapons.resolve_shell_hits()
    end
  end

  describe "expire_shells/2" do
    setup do
      state =
        Arenas.open_field()
        |> Game.new()
        |> Game.start()

      state =
        %{
          state
          | shells: [%Shell{id: 1, owner: :p1, pos: {50.0, 50.0}, vel: {80.0, +0.0}, ttl: 0.2}]
        }

      %{state: state}
    end

    test "ticks down a shells ttl", %{state: state} do
      state =
        state
        |> Weapons.expire_shells(0.1)

      assert %State{shells: [%Shell{id: 1, owner: :p1, ttl: 0.1}]} = state
    end

    test "removes a shell when its ttl reaches zero", %{state: state} do
      state =
        state
        |> Weapons.expire_shells(0.2)

      assert %State{shells: []} = state
    end
  end
end
