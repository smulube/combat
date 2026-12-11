defmodule Combat.GameServerTest do
  use ExUnit.Case, async: true

  alias Combat.GameServer
  alias Combat.Game.Input

  describe "start_game/1" do
    test "ticking moves the game forward" do
      pid = start_supervised!({Combat.GameServer, id: "TEST", tick_ms: :manual})
      GameServer.start_game(pid)
      GameServer.set_input(pid, :p1, %Input{forward: true})

      # run 30 manual ticks
      Enum.each(1..30, fn _ -> send(pid, :tick) end)

      assert %{tanks: [%{id: "p1", x: 36.88, y: 45.0, dir: 0}, %{id: "p2"}]} =
               GameServer.snapshot(pid)
    end

    test "subscribing to topic receives updates" do
      pid = start_supervised!({Combat.GameServer, id: "TEST", tick_ms: :manual})
      GameServer.start_game(pid)
      Phoenix.PubSub.subscribe(Combat.PubSub, GameServer.topic("TEST"))
      send(pid, :tick)
      assert_receive {:snapshot, %{status: "playing"}}
    end
  end
end
