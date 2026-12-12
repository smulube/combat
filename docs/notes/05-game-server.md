# Notes

- GenServer: `start_link` is the public entrypoint to the genserver. The opts passed to the `start_link` function get passed down to the `init` function
- Keyword lists - powerful to use for params passed to the genserver as we can easily split genserver opts from the ones we want to pass through to init.
-
