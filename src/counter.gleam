import gleam/erlang/process.{type Name, type Subject}
import gleam/otp/actor
import gleam/otp/supervision

pub type Message {
  Increment
  Get(reply: Subject(Int))
}

fn handle(count: Int, message: Message) -> actor.Next(Int, Message) {
  case message {
    Increment -> actor.continue(count + 1)
    Get(reply) -> {
      process.send(reply, count)
      actor.continue(count)
    }
  }
}

/// A counter whose subject is tied to whichever process started first.
pub fn start() -> actor.StartResult(Subject(Message)) {
  actor.new(0)
  |> actor.on_message(handle)
  |> actor.start
}

/// A counter registered under `name`, so a restarted counter takes over
/// messages sent to the name.
pub fn supervised(
  name: Name(Message),
) -> supervision.ChildSpecification(Subject(Message)) {
  supervision.worker(fn() {
    actor.new(0)
    |> actor.on_message(handle)
    |> actor.named(name)
    |> actor.start
  })
}
