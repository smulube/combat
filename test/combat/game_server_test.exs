defmodule Combat.GameServerTest do
  use ExUnit.Case, async: true
  import ExUnit.CaptureLog

  alias Combat.GameServer
  alias Combat.Game.Input

  describe "tick" do
    test "moves the game forward" do
      pid = start_supervised!({Combat.GameServer, id: "TICK", tick_ms: :manual})
      GameServer.start_game(pid)
      GameServer.set_input(pid, :p1, %Input{forward: true})

      %{tanks: initial_tanks} = GameServer.snapshot(pid)

      %{x: initial_x} = Enum.find(initial_tanks, fn tank -> tank.id == "p1" end)

      Enum.each(1..30, fn _ -> send(pid, :tick) end)

      %{tanks: final_tanks} = GameServer.snapshot(pid)

      %{x: final_x} = Enum.find(final_tanks, fn tank -> tank.id == "p1" end)

      assert final_x > initial_x
    end

    @tag :slow
    test "broadcasts roughly 30 snapshots per second with the real timer" do
      pid = start_supervised!({Combat.GameServer, id: "REAL"})
      Phoenix.PubSub.subscribe(Combat.PubSub, GameServer.topic("REAL"))
      GameServer.start_game(pid)
      Process.sleep(1100)

      count = count_snapshots(0)
      assert count >= 25
    end
  end

  describe "broadcast" do
    test "publishes updates to the game topic" do
      pid = start_supervised!({Combat.GameServer, id: "PUBSUB", tick_ms: :manual})
      GameServer.start_game(pid)
      Phoenix.PubSub.subscribe(Combat.PubSub, GameServer.topic("PUBSUB"))
      send(pid, :tick)
      assert_receive {:snapshot, %{status: "playing"}}
    end
  end

  describe "lag protection" do
    @tag :slow
    test "skips ticks and logs a warning when the loop falls behind" do
      log =
        capture_log(fn ->
          pid = start_supervised!({Combat.GameServer, id: "LAG"})
          GameServer.start_game(pid)
          :sys.suspend(pid)
          Process.sleep(500)
          :sys.resume(pid)
          state = :sys.get_state(pid)
          assert state.next_tick_at > System.monotonic_time(:millisecond)
        end)

      assert log =~ "lagging"
    end
  end

  defp count_snapshots(acc) do
    receive do
      {:snapshot, _} -> count_snapshots(acc + 1)
    after
      0 -> acc
    end
  end
end
