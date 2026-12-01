# Notes

- Reduce - use `Enum.reduce` to iterate over a list combining all its values
  down into a single value (the reduce part). In Elixir this is implemented via
  a callback function that is given each value from the list, and must return
  the accumulated value.
- resolving shell hits:
  - reduce over the shells, starting from the state with an empty shell list
  - each shell either misses (add it back to shells unchanged), or hits (leave
    it out and apply the hit to the state.)
