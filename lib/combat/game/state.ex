defmodule Combat.Game.State do
  @moduledoc """
  State is a module holding a data structure representing the current state of a
  single game.
  """

  alias Combat.Game.{Input, Arena, Tank, Shell}

  @enforce_keys [:arena]
  defstruct [
    :arena,
    # placeholder value - Game.new/1 always fills both slots
    tanks: %{},
    shells: [],
    inputs: %{p1: Input.new(), p2: Input.new()},
    scores: %{p1: 0, p2: 0},
    time_left: 136.0,
    status: :waiting,
    winner: nil,
    next_id: 1,
    events: []
  ]

  @typedoc """
  The two possible slots (representing the players) that a game may have.
  """
  @type slot() :: :p1 | :p2

  @typedoc """
  A single event triggered by the player or by the game engine.
  """
  @type event() ::
          %{type: :fire, by: slot()}
          | %{type: :hit, victim: slot(), by: slot()}
          | %{type: :game_over}

  @typedoc """
  The snapshot of an event where all atoms are returned as strings.
  """
  @type event_snapshot() ::
          %{type: String.t(), by: String.t()}
          | %{type: String.t(), victim: String.t(), by: String.t()}
          | %{type: String.t()}

  @typedoc """
  The scores for a game (used both internally and externally).
  """
  @type scores() :: %{p1: non_neg_integer(), p2: non_neg_integer()}

  @typedoc """
  Represents the current game state.
  """
  @type t() :: %__MODULE__{
          arena: Arena.t(),
          tanks: %{p1: Tank.t(), p2: Tank.t()},
          shells: [Shell.t()],
          inputs: %{p1: Input.t(), p2: Input.t()},
          scores: scores(),
          time_left: float(),
          status: :waiting | :playing | :over,
          winner: slot() | :draw | nil,
          next_id: pos_integer(),
          events: [event()]
        }

  @typedoc """
  Represents a snapshot of the game state for sending to the browser.
  `time_left` is rounded to 1 decimal place, and `status`, `winner` and event
  values are returned as strings, not atoms.
  """
  @type snapshot() :: %{
          status: String.t(),
          time_left: float(),
          scores: scores(),
          winner: nil | String.t(),
          tanks: [Tank.snapshot()],
          shells: [Shell.snapshot()],
          events: [event_snapshot()]
        }
end
