import Base
import ./Peer.bend as P
import ./Sys.bend as S
import ./Ev.bend as E
import ./Screen.bend as Sc
import ./Json.bend as J

# Session: one independent reader/writer per attached screen. The hub
# alone orders joins and lines. No key, draft or terminal setting crosses.
# At 8192 characters per packet the largest packet fits even in UTF-8.
# A blocked reader loses its own connection, never the hub's event loop.

type sn.Read is Data:
  sn.Idle{}
  sn.Text{s: String}
  sn.Gone{}

def sn.retry(n: Nat, st: U32, +fd: U32, +s: String) -> IO(Bool):
  match n st:
    case _ 0:
      IO.pure(Bool, True{})
    case 1n+p 11:
      do IO<Bool>:
        Unit <- IO.sleep(5)
        k : U32 <- S.mu.post(fd, s)
        sn.retry(p, k, fd, s)
    case _ _:
      IO.pure(Bool, False{})

def sn.send(n: Nat, ok: Bool, +fd: U32, +t: String) -> IO(Bool):
  match n ok:
    case 1n+p True{}:
      do IO<Bool>:
        +one : String = P.pe.write(P.pe.packet(t))
        k : U32 <- S.mu.post(fd, one)
        +sent : Bool <- sn.retry(400n, k, fd, one)
        +rest : String = String.drop(t, 8192n)
        Bool.pick(IO(Bool), String.is_empty(rest), IO.pure(Bool, sent), sn.send(p, sent, fd, rest))
    case _ _:
      IO.pure(Bool, False{})

def sn.post(+fd: U32, +t: String) -> IO(Bool):
  Bool.pick(IO(Bool), Nat.is_le(String.length(t), 4194304n), sn.send(512n, True{}, fd, t), IO.pure(Bool, False{}))

# Wait for a continuation only after a More; a truncated message cannot
# become a command. Bound both partial-frame size and waiting time.
def sn.read(n: Nat, time: Nat, +fd: U32, acc: List<&2, String>, r: Result<&1, &1, U32 & String, String>) -> IO(sn.Read):
  match n time r:
    case 1n+p 1n+q Done{SNil{}}:
      do IO<sn.Read>:
        Unit <- IO.sleep(5)
        v : Result<&1, &1, U32 & String, String> <- S.mu.packet(fd)
        sn.read(1n+p, q, fd, acc, v)
    case 1n+p _ Done{SCon{Chr{43}, t}}:
      do IO<sn.Read>:
        v : Result<&1, &1, U32 & String, String> <- S.mu.packet(fd)
        sn.read(p, time, fd, t <> acc, v)
    case 1n+p _ Done{SCon{Chr{46}, t}}:
      IO.pure(sn.Read, sn.Text{String.join(List.reverse(&2, String, t <> acc), "")})
    case _ _ _:
      IO.pure(sn.Read, sn.Gone{})

def sn.first(+fd: U32, r: Result<&1, &1, U32 & String, String>) -> IO(sn.Read):
  match r:
    case Done{SNil{}}:
      IO.pure(sn.Read, sn.Idle{})
    case _:
      sn.read(512n, 400n, fd, [], r)

def sn.next(+fd: U32) -> IO(sn.Read):
  IO.bind(Result<&1, &1, U32 & String, String>, sn.Read, S.mu.packet(fd), r => sn.first(fd, r))

# Only three kinds of screen events are shared; older scrollback is
# looked up by the client itself, from the same immutable log.
def sn.items(xs: List<&2, String>) -> List<&2, J.Json>:
  match xs:
    case Nil{}: []
    case Con{h,t}: J.JStr{h} <> sn.items(t)

def sn.strs(xs: List<&2, String>) -> J.Json:
  J.JArr{sn.items(xs)}

def sn.status(st: Sc.sc.St) -> String:
  Sc.sc.St{busy, what, since, wait, sent, line, agents, plan, model, effort, speed, blind} = st
  J.js.write(J.JArr{[J.JStr{"state"}, J.JBool{busy}, J.JStr{what}, J.js.nat(since), sn.strs(wait), sn.strs(sent), J.JStr{line}, sn.strs(agents), J.JBool{plan}, J.JStr{model}, J.JStr{effort}, J.JStr{speed}, sn.strs(blind)]})

def sn.put(w: String, k: String, t: String, at: Nat) -> String:
  J.js.write(J.JArr{[J.JStr{"put"}, J.JStr{w}, J.JStr{k}, J.JStr{t}, J.js.nat(at)]})

def sn.shared(x: Sc.sc.In) -> String:
  match x:
    case Sc.sc.State{st}:
      sn.status(st)
    case Sc.sc.Put{w,k,t}:
      sn.put(w,k,t,0n)
    case Sc.sc.PutAt{w,k,t,at}:
      sn.put(w,k,t,at)
    case _:
      ""

# A mailbox per client. On overflow close only that mailbox. The
# socket task owns the descriptor until close, never the broadcaster.
type sn.Peer is Data:
  sn.Peer{id: Nat, out: Chan(String)}

def sn.offer.got(+out: Chan(String), r: Poll<&1, &1, Result<&1, &1, String, Unit>, String>) -> IO(Bool):
  match r:
    case Ready{Done{u}}:
      IO.pure(Bool, True{})
    case Wait{t}:
      IO.bind(Unit, Bool, Chan.close(String,out), u => IO.pure(Bool, False{}))
    case _:
      IO.pure(Bool, False{})

def sn.offer(+out: Chan(String), t: String) -> IO(Bool):
  IO.bind(Poll<&1, &1, Result<&1, &1, String, Unit>, String>, Bool, Chan.try_send(String,out,t,0), r => sn.offer.got(out,r))

# target 0 broadcasts. Empty text to one target removes it.
def sn.fan(xs: List<&2, sn.Peer>, +to: Nat, +t: String) -> IO(List<&2, sn.Peer>):
  match xs:
    case Nil{}:
      IO.pure(List<&2, sn.Peer>, [])
    case Con{sn.Peer{+id,+out},rest}:
      do IO<List<&2, sn.Peer>>:
        keep : Bool <- Bool.pick(IO(Bool), Nat.is_eq(to,0n) || Nat.is_eq(to,id), Bool.pick(IO(Bool),String.is_empty(t),IO.pure(Bool,False{}),sn.offer(out,t)), IO.pure(Bool,True{}))
        +tail : List<&2, sn.Peer> <- sn.fan(rest,to,t)
        return Bool.pick(List<&2, sn.Peer>,keep,sn.Peer{id,out} <> tail,tail)

def sn.console(m: Maybe<&2, Chan(Sc.sc.In)>, x: Sc.sc.In) -> IO(Unit):
  match m x:
    case Some{c} _:
      Sc.sc.tell(c,x)
    case None{} Sc.sc.Bye{done}:
      IO.bind(Result<&1, &1, Unit, Unit>, Unit, Chan.send(Unit,done,Unit{}), r => IO.pure(Unit,Unit{}))
    case _ _:
      IO.pure(Unit,Unit{})

def sn.route(+console: Maybe<&2, Chan(Sc.sc.In)>, +xs: List<&2, sn.Peer>, +x: Sc.sc.In) -> IO(List<&2, sn.Peer>):
  match x:
    # the screen that joins is told the chat's count, then (it alone) the
    # server's own line: its version, so a screen that reattaches after a
    # /restart shows which mugen answers now (the user, 12-16: "After a
    # restart mugen should show the mugen version"). A put as any other, so
    # a screen of an older mugen, left running across the restart, shows it.
    case Sc.sc.Join{id,+out,n,+hello}:
      do IO<List<&2, sn.Peer>>:
        +ok : Bool <- sn.offer(out, "@" ++ U32.show(n))
        ok2 : Bool <- Bool.pick(IO(Bool), ok && Bool.not(String.is_empty(hello)), sn.offer(out, sn.put("", "info", hello, 0n)), IO.pure(Bool, ok))
        return Bool.pick(List<&2, sn.Peer>,ok2,sn.Peer{id,out} <> xs,xs)
    case Sc.sc.Gone{id}:
      sn.fan(xs,id,"")
    case Sc.sc.Return{id,t}:
      sn.fan(xs,id,J.js.write(J.JArr{[J.JStr{"back"},J.JStr{t}]}))
    case _:
      do IO<List<&2, sn.Peer>>:
        Unit <- sn.console(console,x)
        +t : String = sn.shared(x)
        Bool.pick(IO(List<&2, sn.Peer>),String.is_empty(t),IO.pure(List<&2, sn.Peer>,xs),sn.fan(xs,0n,t))

def sn.route.loop(n: Nat, +console: Maybe<&2, Chan(Sc.sc.In)>, +stream: Chan(Sc.sc.In), xs: List<&2, sn.Peer>, m: Maybe<&1, Sc.sc.In>) -> IO(Unit):
  match n m:
    case 1n+p Some{x}:
      do IO<Unit>:
        ys : List<&2, sn.Peer> <- sn.route(console,xs,x)
        next : Maybe<&1, Sc.sc.In> <- Chan.recv(Sc.sc.In,stream)
        sn.route.loop(p,console,stream,ys,next)
    case _ _:
      IO.pure(Unit,Unit{})

def sn.write(+fd: U32, m: Poll<&1, &1, Maybe<&1, String>, Unit>) -> IO(Bool):
  match m:
    case Ready{Some{t}}:
      sn.post(fd,t)
    case Ready{None{}}:
      IO.pure(Bool,False{})
    case Wait{u}:
      IO.pure(Bool,True{})

def sn.take(+hub: Chan(E.ev.Ev), +id: Nat, +pid: U32, r: sn.Read) -> IO(Bool):
  match r:
    case sn.Text{t}:
      IO.bind(Unit,Bool,E.ev.send(hub,E.ev.Remote{id,pid,t}),u => IO.pure(Bool,True{}))
    case sn.Idle{}:
      IO.pure(Bool,True{})
    case sn.Gone{}:
      IO.pure(Bool,False{})

def sn.serve(n: Nat, ok: Bool, +hub: Chan(E.ev.Ev), +id: Nat, +pid: U32, +fd: U32, +out: Chan(String)) -> IO(Unit):
  match n ok:
    case 1n+p True{}:
      do IO<Unit>:
        m : Poll<&1, &1, Maybe<&1, String>, Unit> <- Chan.try_recv(String,out,30)
        a : Bool <- sn.write(fd,m)
        r : sn.Read <- sn.next(fd)
        b : Bool <- sn.take(hub,id,pid,r)
        sn.serve(p,a && b,hub,id,pid,fd,out)
    case _ _:
      do IO<Unit>:
        Unit <- S.mu.drop(fd)
        Unit <- Chan.close(String,out)
        E.ev.send(hub,E.ev.Gone{id})

def sn.accept(n: Nat, +hub: Chan(E.ev.Ev), +sock: U32, +id: Nat, +fd: U32) -> IO(Unit):
  match n fd:
    case 1n+p 0:
      do IO<Unit>:
        Unit <- IO.sleep(60)
        k : U32 <- S.mu.accept(sock)
        sn.accept(p,hub,sock,id,k)
    case 1n+p _:
      do IO<Unit>:
        +out : Chan(String) <- Chan.new(String,128)
        +pid : U32 <- S.mu.peer_pid(fd)
        Unit <- Bool.pick(IO(Unit), U32.is_eq(pid,0), IO.pure(Unit,Unit{}), E.ev.send(hub,E.ev.Join{id,out}))
        # pid 0 is reserved for the console: a failed credential lookup
        # must not let an attached screen borrow its password window.
        Unit <- Bool.pick(IO(Unit), U32.is_eq(pid,0), S.mu.drop(fd), IO.spawn(Unit,sn.serve(Sc.sc.fuel(),True{},hub,id,pid,fd,out)))
        k : U32 <- S.mu.accept(sock)
        sn.accept(p,hub,sock,1n+id,k)
    case _ _:
      IO.pure(Unit,Unit{})

def sn.open(dir: String, +hub: Chan(E.ev.Ev), console: Maybe<&2, Chan(Sc.sc.In)>) -> IO(Maybe<&2, Chan(Sc.sc.In)>):
  do IO<Maybe<&2, Chan(Sc.sc.In)>>:
    sock : U32 <- S.mu.must(U32,"listen",S.mu.link(dir ++ "/lock",1))
    +stream : Chan(Sc.sc.In) <- Chan.new(Sc.sc.In,4096)
    Unit <- IO.spawn(Unit,sn.route.loop(Sc.sc.fuel(),console,stream,[],Some{Sc.sc.Gone{0n}}))
    Unit <- IO.spawn(Unit,sn.accept(Sc.sc.fuel(),hub,sock,2n,0))
    return Some{stream}
