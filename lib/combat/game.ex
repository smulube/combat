defmodule Combat.Game do
  @moduledoc """
  Game exposes functions which are the public API of the core game engine.
  """

  alias Combat.Game.{Arena, State, Tank, Input, Movement, Collision, Shell}

  import Combat.Game.Weapons

  @doc """
  Initialises a new game.
  """
  @spec new(Arena.t()) :: State.t()
  def new(%Arena{spawns: %{p1: p1_spawn, p2: p2_spawn}} = arena) do
    %State{
      arena: arena,
      tanks: %{
        p1: build_tank(:p1, p1_spawn),
        p2: build_tank(:p2, p2_spawn)
      }
    }
  end

  @doc """
  Sets an input into the state and returns the new state struct.
  """
  @spec set_input(State.t(), State.slot(), Input.t()) :: State.t()
  def set_input(%State{} = state, slot, %Input{} = input) when slot in [:p1, :p2] do
    put_in(state.inputs[slot], input)
  end

  @doc """
  Starts the game, by changing the status to :playing if it is initially
  :waiting. Any other status is returned unchanged.
  """
  @spec start(State.t()) :: State.t()
  def start(%State{status: :waiting} = state) do
    %{state | status: :playing}
  end

  def start(%State{} = state), do: state

  @doc """
  This function processes a single game tick, updating the state of a single
  game as a result of user inputs.
  """
  @spec tick(State.t(), float()) :: State.t()
  def tick(%State{status: :playing} = state, dt) do
    state
    |> clear_events()
    |> move_tanks(dt)
    |> fire_shells()
    |> move_shells(dt)
    |> resolve_shell_walls()
    |> resolve_shell_hits()
    |> expire_shells(dt)
    |> tick_clock(dt)
  end

  def tick(%State{} = state, _dt), do: state

  @doc """
  Returns a snapshot of the game state for rending in the client.
  """
  @spec snapshot(State.t()) :: State.snapshot()
  def snapshot(%State{} = state) do
    %{
      status: Atom.to_string(state.status),
      time_left: Float.round(state.time_left, 1),
      scores: state.scores,
      winner: snapshot_winner(state.winner),
      tanks: sorted_tanks(state.tanks),
      shells: Enum.map(state.shells, &Shell.snapshot/1),
      events: Enum.map(state.events, &event_snapshot/1)
    }
  end

  @doc """
  Returns a view of the arena info
  """
  @spec arena_info(State.t()) :: Arena.info()
  def arena_info(%State{} = state) do
    %{width: state.arena.width, height: state.arena.height, walls: state.arena.walls}
  end

  @spec build_tank(State.slot(), Arena.spawn()) :: Tank.t()
  defp build_tank(id, {x, y, dir}) do
    %Tank{
      id: id,
      pos: {x, y},
      dir: dir
    }
  end

  # move_tanks/2 attempts to update both tanks position given the current inputs
  # by calling Movement.move_tank/4 for each tank. This check also checks for
  # collisions with the other tank, and for fairness this check happens with the
  # previous location of each tank.
  defp move_tanks(
         %State{
           arena: arena,
           tanks: %{p1: p1_tank, p2: p2_tank},
           inputs: %{p1: p1_input, p2: p2_input}
         } = state,
         dt
       ) do
    new_p1 = Movement.move_tank(p1_tank, p1_input, dt, [Tank.bounds(p2_tank) | arena.walls])
    new_p2 = Movement.move_tank(p2_tank, p2_input, dt, [Tank.bounds(p1_tank) | arena.walls])

    {new_p1, new_p2} =
      if Collision.overlaps?(Tank.bounds(new_p1), Tank.bounds(new_p2)) do
        # if the tanks overlap we want to restore the original position of the
        # tank, but keep all other changes that move_tank applied
        {%{new_p1 | pos: p1_tank.pos}, %{new_p2 | pos: p2_tank.pos}}
      else
        {new_p1, new_p2}
      end

    %{state | tanks: %{p1: new_p1, p2: new_p2}}
  end

  defp clear_events(%State{} = state) do
    %{state | events: []}
  end

  defp tick_clock(%State{} = state, dt) do
    %{state | time_left: max(state.time_left - dt, 0.0)}
    |> maybe_end_game()
  end

  defp maybe_end_game(%State{time_left: +0.0} = state) do
    %{
      state
      | status: :over,
        winner: winner(state.scores),
        events: state.events ++ [%{type: :game_over}]
    }
  end

  defp maybe_end_game(%State{} = state), do: state

  defp winner(%{p1: p1_score, p2: p2_score}) when p1_score > p2_score, do: :p1
  defp winner(%{p1: p1_score, p2: p2_score}) when p2_score > p1_score, do: :p2
  defp winner(_), do: :draw

  defp snapshot_winner(nil), do: nil
  defp snapshot_winner(winner), do: Atom.to_string(winner)

  defp event_snapshot(%{type: :fire} = event),
    do: %{type: Atom.to_string(event.type), by: Atom.to_string(event.by)}

  defp event_snapshot(%{type: :hit} = event),
    do: %{
      type: Atom.to_string(event.type),
      victim: Atom.to_string(event.victim),
      by: Atom.to_string(event.by)
    }

  defp event_snapshot(%{type: :game_over} = event),
    do: %{type: Atom.to_string(event.type)}

  defp sorted_tanks(tanks) do
    tanks
    |> Enum.sort_by(fn {k, _} -> k end)
    |> Enum.map(fn {_, v} -> Tank.snapshot(v) end)
  end
end
