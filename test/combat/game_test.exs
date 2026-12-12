defmodule Combat.GameTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Combat.Game
  alias Combat.Game.{State, Arenas, Tank, Input, Collision, Shell}
  import Combat.GameHelpers

  doctest Combat.Game

  describe "new/1" do
    test "initialises tanks at the spawn positions" do
      arena = Arenas.open_field()
      state = Game.new(arena)
      %{p1: {x1, y1, dir1}, p2: {x2, y2, dir2}} = arena.spawns

      assert %State{
               tanks: %{
                 p1: %Tank{pos: {^x1, ^y1}, dir: ^dir1},
                 p2: %Tank{pos: {^x2, ^y2}, dir: ^dir2}
               }
             } = state
    end

    test "starts in the waiting state with zero scores" do
      state = Game.new(Arenas.open_field())

      assert %State{
               status: :waiting,
               scores: %{p1: 0, p2: 0}
             } = state
    end
  end

  describe "set_input/3" do
    test "sets a p1 input to the state" do
      state = Game.new(Arenas.open_field())

      assert %State{inputs: %{p1: %Input{fire: true}}} =
               Game.set_input(state, :p1, %Input{fire: true})
    end

    test "raises if given an unknown slot" do
      state = Game.new(Arenas.open_field())

      # building atom at runtime means we don't see the noisy type warning
      slot = String.to_atom("p3")

      assert_raise FunctionClauseError, fn ->
        Game.set_input(state, slot, %Input{forward: true})
      end
    end
  end

  describe "start/1" do
    test "sets status to :playing if game is waiting" do
      state = Game.new(Arenas.open_field())

      assert %State{status: :playing} = Game.start(state)
    end

    test "doesn't change status if game is over" do
      state = Game.new(Arenas.open_field())

      state = %{state | status: :over}

      assert %State{status: :over} = Game.start(state)
    end

    test "doesn't change status if already playing" do
      state = Game.new(Arenas.open_field())

      state = %{state | status: :playing}

      assert %State{status: :playing} = Game.start(state)
    end
  end

  describe "tick/2" do
    setup do
      %{
        state: Game.new(Arenas.open_field())
      }
    end

    test "returns state unchanged if not playing", %{state: state} do
      assert ^state = Game.tick(state, 0.1)
    end

    test "moves both tanks after tick", %{state: state} do
      state = Game.start(state)
      state = %{state | inputs: %{p1: %Input{forward: true}, p2: %Input{forward: true}}}

      assert %State{
               tanks: %{
                 p1: %Tank{pos: {28.0, 45.0}, dir: 0},
                 p2: %Tank{pos: {132.0, 45.0}, dir: 8}
               }
             } =
               Game.tick(state, 0.1)
    end

    test "head on collision between tanks blocks each other", %{state: state} do
      state = Game.start(state)

      state = %{
        state
        | tanks: %{
            p1: %Tank{id: :p1, pos: {12.0, 50.0}, dir: 0},
            p2: %Tank{id: :p2, pos: {19.0, 50.0}, dir: 8}
          },
          inputs: %{p1: %Input{forward: true}, p2: %Input{forward: true}}
      }

      assert %State{tanks: %{p1: %Tank{pos: {12.0, 50.0}}, p2: %Tank{pos: {19.0, 50.0}}}} =
               Game.tick(state, 0.1)
    end

    test "overlapping moves are undone but rotation and cooldown are kept", %{state: state} do
      state = Game.start(state)

      state = %{
        state
        | tanks: %{
            # facing east
            p1: %Tank{id: :p1, pos: {74.25, 50.0}, dir: 0},
            # facing west
            p2: %Tank{id: :p2, pos: {81.75, 50.0}, dir: 8}
          },
          inputs: %{p1: %Input{forward: true, left: true}, p2: %Input{forward: true}}
      }

      # fire a single game tick
      state = Game.tick(state, 1 / 30)

      turn_interval = Tank.turn_interval()

      # assert tank's positions unchanged (due to overlap) but p1 still turning
      assert %State{
               tanks: %{
                 p1: %Tank{
                   id: :p1,
                   pos: {74.25, 50.0},
                   dir: 15,
                   turn_cooldown: ^turn_interval
                 },
                 p2: %Tank{id: :p2, pos: {81.75, 50.0}, dir: 8}
               }
             } = state
    end

    test "makes progress after tanks block", %{state: state} do
      state = Game.start(state)

      state = %{
        state
        | tanks: %{
            # facing east
            p1: %Tank{id: :p1, pos: {74.25, 50.0}, dir: 0},
            # facing west
            p2: %Tank{id: :p2, pos: {81.75, 50.0}, dir: 8}
          },
          inputs: %{p1: %Input{forward: true, left: true}, p2: %Input{forward: true}}
      }

      states = run_history(state, 30)

      # assert tanks never overlap
      assert Enum.all?(states, fn s ->
               not Collision.overlaps?(Tank.bounds(s.tanks.p1), Tank.bounds(s.tanks.p2))
             end)

      # assert tanks have made progress
      assert %State{
               tanks: %{p1: %Tank{pos: {x1, y1}, dir: 6}, p2: %Tank{pos: {x2, y2}, dir: 8}}
             } =
               List.last(states)

      assert_in_delta(60.70, x1, 1.0e-2)
      assert_in_delta(41.46, y1, 1.0e-2)

      assert x2 < 81.75
      assert 50.0 = y2
    end

    test "full hit and spin cycle from one tank to another", %{state: state} do
      # Arrange: p1 faces east towards p2. p2 holds forward the whole time, so
      # we can see that input is ignored while spinning and obeyed afterwards.
      state =
        state
        |> Game.start()
        |> update_tank(:p1, pos: {25.0, 45.0}, dir: 0)
        |> update_tank(:p2, pos: {70.0, 45.0}, dir: 8)
        |> Game.set_input(:p1, %Input{fire: true})
        |> Game.set_input(:p2, %Input{forward: true})

      # Phase 1 - fire: one tick with fire held creates exactly one shell
      state = Game.tick(state, 1 / 30)

      assert %State{
               shells: [%Shell{owner: :p1, pos: {x0, y0}}],
               events: [%{type: :fire, by: :p1}]
             } = state

      # release fire so p1 can't shoot again and muddy the timeline
      state = Game.set_input(state, :p1, %Input{})

      # Act: record a timeline long enough for flight + spin + recovery, then
      # find the hit rather than guessing which tick it lands on
      states = run_history(state, 60)

      hit_index =
        Enum.find_index(states, fn s -> Enum.any?(s.events, &match?(%{type: :hit}, &1)) end)

      assert hit_index, "expected p1's shell to hit p2 within 60 ticks"

      {before_hit, [hit_state | after_hit]} = Enum.split(states, hit_index)

      # Phase 2 - flight: one shell travelling east in a straight line, no score
      assert Enum.all?(before_hit, fn s ->
               match?(
                 %State{
                   scores: %{p1: 0, p2: 0},
                   shells: [%Shell{owner: :p1, pos: {_, ^y0}}],
                   tanks: %{p2: %Tank{spin: +0.0}}
                 },
                 s
               )
             end)

      shell_xs = Enum.map(before_hit, fn %State{shells: [%Shell{pos: {x, _}}]} -> x end)
      assert shell_xs == Enum.sort(shell_xs)
      assert Enum.all?(shell_xs, &(&1 > x0))

      # Phase 3 - hit: shell gone, p1 scores, p2 starts spinning
      spin_time = Tank.spin_time()

      assert %State{
               shells: [],
               scores: %{p1: 1, p2: 0},
               tanks: %{p2: %Tank{spin: ^spin_time, pos: hit_pos}},
               events: events
             } = hit_state

      assert %{type: :hit, victim: :p2, by: :p1} in events

      # Phase 4 - spin-out: p2 holds forward but stays put while rotating
      {spinning, recovered} = Enum.split_while(after_hit, fn s -> s.tanks.p2.spin > 0.0 end)

      # the hit tick plus the spinning ticks should last about spin_time
      assert_in_delta (length(spinning) + 1) / 30, spin_time, 2 / 30

      assert Enum.all?(spinning, fn s -> s.tanks.p2.pos == hit_pos end)

      spin_dirs = spinning |> Enum.map(fn s -> s.tanks.p2.dir end) |> Enum.uniq()
      assert length(spin_dirs) > 1

      # Phase 5 - recovery: spin is over and forward moves p2 again. It drives
      # off in whatever direction the spin left it facing, so only check that
      # it has left the spot where it was hit.
      assert [_ | _] = recovered
      assert Enum.all?(recovered, fn s -> s.tanks.p2.spin == 0.0 end)
      assert Enum.all?(recovered, fn s -> s.scores == %{p1: 1, p2: 0} end)
      assert List.last(recovered).tanks.p2.pos != hit_pos
    end

    test "game ends when time_left runs out, and allocates winner", %{state: state} do
      state =
        state
        |> Game.start()

      state = %{state | time_left: 1.5, scores: %{p1: 3, p2: 4}}

      # Act: record a timeline long enough for game to end
      states = run_history(state, 60)

      final_state = List.last(states)

      assert %State{status: :over, winner: :p2, events: [%{type: :game_over}], time_left: +0.0} =
               final_state
    end

    test "holding fire creates never more than one shell at a time", %{state: state} do
      state =
        state
        |> Game.start()
        |> update_tank(:p1, pos: {25.0, 45.0}, dir: 8)
        |> Game.set_input(:p1, %Input{fire: true})

      states = run_history(state, 60)

      assert Enum.all?(states, fn s ->
               Enum.count(s.shells, &(&1.owner == :p1)) <= 1
             end)
    end

    test "holding fire launches multiple shells after cooldown", %{state: state} do
      state =
        state
        |> Game.start()
        |> update_tank(:p1, pos: {25.0, 45.0}, dir: 8)
        |> Game.set_input(:p1, %Input{fire: true})

      states = run_history(state, 60)

      events =
        states
        |> Enum.flat_map(& &1.events)

      assert length(events) > 2
    end

    test "shells expire after their lifetime in open space", %{state: state} do
      state =
        state
        |> Game.start()
        # facing east
        |> update_tank(:p1, pos: {25.0, 45.0}, dir: 0)
        |> update_tank(:p2, pos: {75.0, 75.0}, dir: 12)
        |> Game.set_input(:p1, %Input{fire: true})

      state = Game.tick(state, 1 / 30.0)

      state = Game.set_input(state, :p1, %Input{})

      states = run_history(state, 60)

      shell_gone_index = Enum.find_index(states, &(&1.shells == []))
      # expect shell to be gone around shell lifetime
      assert_in_delta shell_gone_index, Shell.lifetime() / (1 / 30.0), 2

      %State{shells: [%Shell{ttl: ttl}]} = Enum.at(states, shell_gone_index - 1)

      assert_in_delta ttl, 1 / 30.0, 0.001

      hits =
        states
        |> Enum.flat_map(& &1.events)
        |> Enum.filter(&match?(%{type: :hit}, &1))

      assert [] = hits
    end
  end

  describe "snapshot/1" do
    setup do
      state =
        Game.new(Arenas.open_field())
        |> Game.start()
        |> update_tank(:p1, pos: {25.0, 45.0}, dir: 0)
        |> update_tank(:p2, pos: {70.0, 45.0}, dir: 8)
        |> Game.set_input(:p1, %Input{fire: true})
        |> Game.set_input(:p2, %Input{forward: true})

      # tick so the shell fires
      state = Game.tick(state, 1 / 30)

      # clear the fire input
      state = Game.set_input(state, :p1, %Input{})

      states = run_history(state, 60)

      hit_index =
        Enum.find_index(states, fn s -> Enum.any?(s.events, &match?(%{type: :hit}, &1)) end)

      %{state: Enum.at(states, hit_index)}
    end

    test "survives json encoding (Jason)", %{state: state} do
      snapshot =
        Game.snapshot(state)

      encoded_snapshot = Jason.encode!(snapshot)
      decoded_snapshot = Jason.decode!(encoded_snapshot, keys: :atoms)

      assert ^snapshot = decoded_snapshot
    end

    test "survives json encoding (JSON)", %{state: state} do
      snapshot =
        Game.snapshot(state)

      encoded_snapshot = JSON.encode!(snapshot)
      decoded_snapshot = Jason.decode!(encoded_snapshot, keys: :atoms)

      assert ^snapshot = decoded_snapshot
    end

    test "snapshot always returns tanks in sorted order", %{state: state} do
      snapshot = Game.snapshot(state)

      tank_ids = snapshot.tanks |> Enum.map(fn t -> t.id end)
      assert ["p1", "p2"] = tank_ids
    end
  end

  describe "invariants" do
    property "tanks never overlap walls or each other whatever the inputs" do
      check all(script <- list_of({input_gen(), input_gen(), integer(1..20)}, max_length: 500)) do
        state =
          Arenas.maze()
          |> Game.new()
          |> Game.start()

        Enum.reduce(script, state, fn {p1_input, p2_input, steps}, game ->
          states =
            game
            |> Game.set_input(:p1, p1_input)
            |> Game.set_input(:p2, p2_input)
            |> run_history(steps)

          # assert p1 and p2 never overlap walls or each other
          Enum.each(states, fn s ->
            refute Collision.any_overlap?(Tank.bounds(s.tanks.p1), s.arena.walls)
            refute Collision.any_overlap?(Tank.bounds(s.tanks.p2), s.arena.walls)
            refute Collision.overlaps?(Tank.bounds(s.tanks.p1), Tank.bounds(s.tanks.p2))
          end)

          List.last(states)
        end)
      end
    end
  end

  # input_gen() is a stream_data generator that returns a new value each time
  # StreamData asks for a value. Used to create the random movement for the
  # property test above. Note that the generators below are very naive, 25% of
  # the time it will return true for both forward and back or both left and
  # right which won't result in any change in state. StreamData does provide
  # tools for biasing the generated stream but adding this is a refinement.
  defp input_gen() do
    gen all(
          forward <- boolean(),
          back <- boolean(),
          left <- boolean(),
          right <- boolean()
        ) do
      %Input{forward: forward, back: back, left: left, right: right}
    end
  end
end
