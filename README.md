# batch

Companion code for the post "Supervisors: designing failure domains in Gleam".

| Module          | What it shows |
|-----------------|---------------|
| `batch_sup`     | A batch of randomly crashing jobs as `Transient` children of a one-for-one `static_supervisor`, with a configurable restart budget. |
| `result_batch`  | The same batch with failures as `Result` values and per-job retries, no supervisor. |
| `factory_batch` | The batch on a `factory_supervisor`, showing that `start_child` kills the caller once the supervisor has given up. |
| `counter`       | A small actor, used to show that an unnamed `Subject` goes stale after a restart and a named one doesn't (but the state is still lost). |
| `batch`         | `main`: runs every experiment from the post and prints the results. |

## Development

```sh
gleam run   # run the experiments (the restart-budget table takes a few seconds)
gleam test  # run the tests
```

Tested with Gleam 1.18.1 and 1.19.2, gleam_otp 1.3.0, gleam_erlang 1.3.0, OTP 28.
