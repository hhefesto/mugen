import Base

# One prompt (mugen agy -p), pure. The CLI gets a single user event on
# stdin, not the chat. Neither the CLI's progress nor a partial answer
# should turn into a successful print. LAWS.bend states this gate's laws.
# Every def is prefixed op.

def op.single(rs: List<&2, Maybe<&2, String>>) -> Maybe<&2, String>:
  match rs:
    case r <> Nil{}:
      r
    case _:
      None{}

def op.answer(clean: Bool, rs: List<&2, Maybe<&2, String>>) -> Maybe<&2, String>:
  match clean:
    case True{}:
      op.single(rs)
    case False{}:
      None{}
