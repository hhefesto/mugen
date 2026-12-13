import Base
import ./Session.bend as Sn
import ./Sys.bend as S
import ./Screen.bend as Sc
import ./Hub.bend as H
import ./Ev.bend as E
import ./Text.bend as T
import ./Json.bend as J

# Client: the ordinary full screen with a proxy for its hub. It never
# opens the log for writing or starts a provider. History search is local.
def cl.texts(xs: List<&2, J.Json>) -> List<&2, String>:
  match xs:
    case Con{J.JStr{h},t}: h <> cl.texts(t)
    case _: []

def cl.time(t: String) -> Nat:
  Maybe.default(&2,Nat,Nat.read(t),0n)

def cl.event(j: Maybe<&2, J.Json>) -> Maybe<&2, Sc.sc.In>:
  match j:
    case Some{J.JArr{[J.JStr{"state"},J.JBool{busy},J.JStr{what},J.JNum{since},J.JArr{wait},J.JArr{sent},J.JStr{line},J.JArr{agents},J.JBool{plan},J.JStr{model},J.JStr{effort},J.JStr{speed},J.JArr{blind}]}}:
      Some{Sc.sc.State{Sc.sc.St{busy,what,cl.time(since),cl.texts(wait),cl.texts(sent),line,cl.texts(agents),plan,model,effort,speed,cl.texts(blind)}}}
    case Some{J.JArr{[J.JStr{"put"},J.JStr{w},J.JStr{k},J.JStr{t},J.JNum{at}]}}:
      Some{Sc.sc.PutAt{w,k,t,cl.time(at)}}
    case Some{J.JArr{[J.JStr{"back"},J.JStr{t}]}}:
      Some{Sc.sc.Back{t}}
    case _:
      None{}

def cl.show(c: Chan(Sc.sc.In), m: Maybe<&2, Sc.sc.In>) -> IO(U32):
  match m:
    case Some{x}:
      IO.bind(Unit,U32,Sc.sc.tell(c,x),u => IO.pure(U32,0))
    case None{}:
      IO.pure(U32,1)

# The count is ordered before all live updates: read exactly [from,N).
def cl.read(+dir: String, +c: Chan(Sc.sc.In), r: Sn.sn.Read) -> IO(U32):
  match r:
    case Sn.sn.Idle{}:
      IO.pure(U32,25)
    case Sn.sn.Gone{}:
      IO.pure(U32,1)
    case Sn.sn.Text{SCon{Chr{64},t}}:
      +count = U32.from_nat(cl.time(t))
      +n = U32.min(count,60)
      +start = (count - n : U32)
      do IO<U32>:
        Unit <- Sc.sc.tell(c,Sc.sc.Fresh{start})
        Unit <- H.hb.recent(U32.to_nat(n),dir,c,start)
        Unit <- Sc.sc.tell(c,Sc.sc.Put{"","info","attached to mugen · /quit detaches this screen"})
        return 0
    case Sn.sn.Text{t}:
      cl.show(c,cl.event(J.js.read(t)))

# 0 continue, 1 connection lost, 2 local quit
def cl.input(+dir: String, +c: Chan(Sc.sc.In), +fd: U32, m: Poll<&1,&1,Maybe<&1,E.ev.Ev>,Unit>) -> IO(U32):
  match m:
    case Ready{Some{E.ev.Line{+t}}}:
      +quit = String.eq(H.hb.word.go(T.tx.trim(t),""),"/quit")
      Bool.pick(IO(U32),quit,IO.pure(U32,2),
        IO.bind(Bool,U32,Sn.sn.post(fd,t),ok => IO.pure(U32,Bool.pick(U32,ok,0,1))))
    case Ready{Some{E.ev.Older{+before,n}}}:
      do IO<U32>:
        x : Sc.sc.In <- H.hb.older.go(4000n,U32.is_eq(before,0),dir,before,before,U32.max(n,1),[])
        Unit <- Sc.sc.tell(c,x)
        return 0
    case Wait{u}:
      IO.pure(U32,0)
    case _:
      IO.pure(U32,2)

# The owner back (a /restart execs it; its service restarts it): a new
# connection, else nothing after n tries half a second apart.
def cl.fd(r: Result<&1,&1,U32 & String,U32>) -> Maybe<&2,U32>:
  match r:
    case Done{fd}:
      Some{fd}
    case Fail{e}:
      None{}

def cl.relink(n: Nat, +lock: String, m: Maybe<&2,U32>) -> IO(Maybe<&2,U32>):
  match n m:
    case _ Some{fd}:
      IO.pure(Maybe<&2,U32>,Some{fd})
    case 1n+p None{}:
      do IO<Maybe<&2,U32>>:
        Unit <- IO.sleep(500)
        r : Result<&1,&1,U32 & String,U32> <- S.mu.link(lock,0)
        cl.relink(p,lock,cl.fd(r))
    case _ _:
      IO.pure(Maybe<&2,U32>,None{})

def cl.bye(+st: U32, +c: Chan(Sc.sc.In)) -> IO(Unit):
  do IO<Unit>:
    +done : Chan(Unit) <- Chan.new(Unit,1)
    Unit <- Sc.sc.tell(c,Sc.sc.Bye{done})
    d : Maybe<&1, Unit> <- Chan.recv(Unit,done)
    Bool.pick(IO(Unit),U32.is_eq(st,2),IO.exit(0),IO.die(Unit,1,"mugen: the server did not come back; run mugen again to reattach"))

# Lines typed while it was away wait in this screen's queue and go to
# the owner that answers; a screen that never reconnects says so.
# States: 0 attached, 1 lost (reattach), 2 /quit, 3 lost for good (the
# descriptor already closed).
def cl.again(m: Maybe<&2,U32>) -> U32:
  match m:
    case Some{fd}:
      0
    case None{}:
      3

def cl.loop(n: Nat, +st: U32, +dir: String, +c: Chan(Sc.sc.In), +hub: Chan(E.ev.Ev), +fd: U32) -> IO(Unit):
  match n st:
    case 1n+p 0:
      do IO<Unit>:
        r : Sn.sn.Read <- Sn.sn.next(fd)
        +k : U32 <- cl.read(dir,c,r)
        m : Poll<&1,&1,Maybe<&1,E.ev.Ev>,Unit> <- Chan.try_recv(E.ev.Ev,hub,k)
        next : U32 <- Bool.pick(IO(U32),U32.is_eq(k,1),IO.pure(U32,1),cl.input(dir,c,fd,m))
        cl.loop(p,next,dir,c,hub,fd)
    case 1n+p 1:
      do IO<Unit>:
        Unit <- S.mu.drop(fd)
        Unit <- Sc.sc.tell(c,Sc.sc.Put{"","info","lost mugen's server (a /restart?); reattaching for a minute…"})
        +m : Maybe<&2,U32> <- cl.relink(120n,dir ++ "/lock",None{})
        cl.loop(p,cl.again(m),dir,c,hub,Maybe.default(&2,U32,m,0))
    case _ _:
      do IO<Unit>:
        Unit <- Bool.pick(IO(Unit),U32.is_eq(st,3),IO.pure(Unit,Unit{}),S.mu.drop(fd))
        cl.bye(st,c)

def cl.run(+home: String, +dir: String, +fd: U32) -> IO(Unit):
  do IO<Unit>:
    +hub : Chan(E.ev.Ev) <- Chan.new(E.ev.Ev,128)
    +c : Chan(Sc.sc.In) <- Chan.new(Sc.sc.In,4096)
    pane : String <- S.mu.env("TMUX_PANE","")
    Unit <- H.hb.tmux.keys(Bool.not(String.is_empty(pane)))
    Unit <- IO.spawn(Unit,Sc.sc.run(hub,c,home,dir ++ "/history",dir))
    cl.loop(Sc.sc.fuel(),0,dir,c,hub,fd)
