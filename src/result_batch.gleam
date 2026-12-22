import gleam/erlang/process
import gleam/float
import gleam/int

/// Run `jobs` jobs concurrently. Each attempt fails with probability
/// `crash_chance` and each job retries up to `retries` times.
/// Returns Ok(n) for jobs that finished and Error(n) for jobs that gave up.
pub fn run(
  jobs jobs: Int,
  crash_chance crash_chance: Float,
  retries retries: Int,
) -> List(Result(Int, Int)) {
  let results = process.new_subject()
  int.range(from: 1, to: jobs + 1, with: Nil, run: fn(_, n) {
    process.spawn(fn() {
      process.send(results, attempt(n, crash_chance, retries))
    })
    Nil
  })
  int.range(from: 0, to: jobs, with: [], run: fn(acc, _) {
    let assert Ok(result) = process.receive(results, 5000)
    [result, ..acc]
  })
}

fn attempt(n: Int, crash_chance: Float, retries: Int) -> Result(Int, Int) {
  case float.random() <. crash_chance, retries {
    False, _ -> Ok(n)
    True, 0 -> Error(n)
    True, _ -> attempt(n, crash_chance, retries - 1)
  }
}
