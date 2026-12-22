/-!
# LeanSpecCore — Relational Partial Specification & Mechanical Diagnosis Kernel

Faithfully implements the official LeanHardware Stage 1 relational semantics
(`LeanSpec/Core.lean` + `LeanSpec/Property.lean`) in a single zero-dependency Lean 4 module:

  admits : Cfg → Ctx → Obs → Bool

Four mechanical diagnoses over a cost-sorted finite projection domain:
  - |admitSet c| = 0                        -> CONTRADICTION (queryDeadness)
  - |admitSet c| > 1                        -> INCOMPLETENESS (queryFreedom / emitHole)
  - admitSet cfgA c ≠ admitSet cfgB c       -> AMBIGUITY (queryDifference / queryDiscriminating)
  - admitSet cfgA = admitSet cfgB ∀ legal c -> REDUNDANCY (queryEquivalence)

Plus Property Checking:
  - entailment, violation counterexamples, vacuity/inertness detection,
    and candidate-space Property Pinning (vacuous / violated / pinning / narrowing / independent).
-/

namespace LeanSpec

/-! ## Minimal Dependency-Free JSON Emitter -/

def jesc (s : String) : String :=
  s.foldl (fun acc ch =>
    acc ++ (match ch with
            | '"'  => "\\\""
            | '\\' => "\\\\"
            | '\n' => "\\n"
            | '\t' => "\\t"
            | '\r' => "\\r"
            | c    => c.toString)) ""

def jstr (s : String) : String := "\"" ++ jesc s ++ "\""
def jnat (n : Nat) : String := toString n
def jbool (b : Bool) : String := if b then "true" else "false"
def jarr (xs : List String) : String := "[" ++ String.intercalate "," xs ++ "]"
def jobj (kvs : List (String × String)) : String :=
  "{" ++ String.intercalate "," (kvs.map (fun kv => jstr kv.1 ++ ":" ++ kv.2)) ++ "}"

def emit (payload : String) : IO Unit := IO.println ("LEANSPEC:" ++ payload)

/-! ## Core Admitted Set & Helpers -/

def admitSet {C O : Type} (adm : C → O → Bool) (obs : List O) (c : C) : List O :=
  obs.filter (adm c)

def firstWhere {C : Type} (p : C → Bool) : List C → Option C
  | []      => none
  | c :: cs => if p c then some c else firstWhere p cs

def sortedByCost {C : Type} (cost : C → Nat) : List C → Bool
  | []           => true
  | [_]          => true
  | a :: b :: cs => cost a ≤ cost b && sortedByCost cost (b :: cs)

def allPairs {α : Type} : List α → List (α × α)
  | []      => []
  | x :: xs => xs.map (fun y => (x, y)) ++ allPairs xs

/-! ## Four Mechanical Queries -/

def queryDifference {C O : Type} [DecidableEq O]
    (admA admB : C → O → Bool) (obs : List O) (ctxs : List C) (legal : C → Bool) : Option C :=
  firstWhere (fun c => legal c && (admitSet admA obs c != admitSet admB obs c)) ctxs

def queryEquivalence {C O : Type} [DecidableEq O]
    (admA admB : C → O → Bool) (obs : List O) (ctxs : List C) (legal : C → Bool) : Bool :=
  ctxs.all (fun c => !legal c || (admitSet admA obs c == admitSet admB obs c))

def queryFreedom {C O : Type}
    (adm : C → O → Bool) (obs : List O) (ctxs : List C) (legal : C → Bool) : Option C :=
  firstWhere (fun c => legal c && (admitSet adm obs c).length > 1) ctxs

def queryDeadness {C O : Type}
    (adm : C → O → Bool) (obs : List O) (ctxs : List C) (legal : C → Bool) : Option C :=
  firstWhere (fun c => legal c && (admitSet adm obs c).isEmpty) ctxs

def disjointAt {C O : Type}
    (admA admB : C → O → Bool) (obs : List O) (c : C) : Bool :=
  (admitSet admA obs c).all (fun o => !admB c o)

def queryDiscriminating {C O : Type} [DecidableEq O]
    (admA admB : C → O → Bool) (obs : List O) (ctxs : List C) (legal : C → Bool) : Option C :=
  firstWhere (fun c => legal c
                       && (admitSet admA obs c != admitSet admB obs c)
                       && disjointAt admA admB obs c) ctxs

def pinningAt {C O : Type}
    (adms : List (C → O → Bool)) (obs : List O) (c : C) : Bool :=
  (allPairs adms).all (fun p => disjointAt p.1 p.2 obs c)

def determinedEverywhere {C O : Type}
    (adm : C → O → Bool) (obs : List O) (ctxs : List C) (legal : C → Bool) : Bool :=
  ctxs.all (fun c => !legal c || (admitSet adm obs c).length == 1)

/-! ## Candidate-Space Splitting -/

def partitionAt {C O : Type} [DecidableEq O]
    (cands : List (String × (C → O → Bool))) (obs : List O) (c : C) : List (List String) :=
  let step : List (List O × List String) → (String × (C → O → Bool)) → List (List O × List String) :=
    fun groups cand =>
      let s := admitSet cand.2 obs c
      if groups.any (fun g => g.1 == s) then
        groups.map (fun g => if g.1 == s then (g.1, g.2 ++ [cand.1]) else g)
      else groups ++ [(s, [cand.1])]
  (cands.foldl step []).map (·.2)

def splitWidth (groups : List (List String)) : Nat :=
  groups.foldl (fun m g => max m g.length) 0

def bestSplit {C O : Type} [DecidableEq O]
    (cands : List (String × (C → O → Bool))) (obs : List O) (ctxs : List C) (legal : C → Bool)
    : Option (C × List (List String)) :=
  ctxs.foldl (fun best c =>
    if !legal c then best else
    let g := partitionAt cands obs c
    if g.length ≤ 1 then best else
    match best with
    | none => some (c, g)
    | some (_, gb) => if splitWidth g < splitWidth gb then some (c, g) else best) none

/-! ## Case Bundle -/

structure Case (C O : Type) where
  ctxs    : List C
  obs     : List O
  legal   : C → Bool
  cost    : C → Nat
  ctxJson : C → String
  ctxLean : C → String
  obsJson : O → String

def deadSomewhere {C O : Type}
    (cs : Case C O) (adm : C → O → Bool) : Bool :=
  (queryDeadness adm cs.obs cs.ctxs cs.legal).isSome

/-! ## Diagnosis JSON Emitters -/

def emitDomain {C O : Type} (cs : Case C O) : IO Unit :=
  emit (jobj [("query", jstr "domain"),
              ("ctx_total", jnat cs.ctxs.length),
              ("ctx_legal", jnat (cs.ctxs.filter cs.legal).length),
              ("obs_total", jnat cs.obs.length),
              ("cost_sorted", jbool (sortedByCost cs.cost cs.ctxs)),
              ("max_cost", jnat (cs.ctxs.foldl (fun m c => max m (cs.cost c)) 0))])

def emitDifference {C O : Type} [DecidableEq O]
    (cs : Case C O) (name tagA tagB : String) (admA admB : C → O → Bool) : IO Unit :=
  let dA := deadSomewhere cs admA
  let dB := deadSomewhere cs admB
  let disc := queryDiscriminating admA admB cs.obs cs.ctxs cs.legal
  match (match disc with | some c => some c | none => queryDifference admA admB cs.obs cs.ctxs cs.legal) with
  | none =>
      emit (jobj [("query", jstr "difference"), ("choice", jstr name),
                  ("a", jstr tagA), ("b", jstr tagB), ("separated", jbool false),
                  ("a_dead", jbool dA), ("b_dead", jbool dB)])
  | some c =>
      emit (jobj [("query", jstr "difference"), ("choice", jstr name),
                  ("a", jstr tagA), ("b", jstr tagB), ("separated", jbool true),
                  ("a_dead", jbool dA), ("b_dead", jbool dB),
                  ("discriminating", jbool disc.isSome),
                  ("cost", jnat (cs.cost c)), ("ctx", cs.ctxJson c),
                  ("ctx_lean", jstr (cs.ctxLean c)),
                  ("a_admits", jarr ((admitSet admA cs.obs c).map cs.obsJson)),
                  ("b_admits", jarr ((admitSet admB cs.obs c).map cs.obsJson))])

def emitEquivalence {C O : Type} [DecidableEq O]
    (cs : Case C O) (name tagA tagB : String) (admA admB : C → O → Bool) : IO Unit :=
  emit (jobj [("query", jstr "equivalence"), ("choice", jstr name),
              ("a", jstr tagA), ("b", jstr tagB),
              ("equivalent", jbool (queryEquivalence admA admB cs.obs cs.ctxs cs.legal)),
              ("domain", jnat cs.ctxs.length)])

def emitFreedom {C O : Type}
    (cs : Case C O) (name : String) (adm : C → O → Bool) : IO Unit :=
  match queryFreedom adm cs.obs cs.ctxs cs.legal with
  | none => emit (jobj [("query", jstr "freedom"), ("cfg", jstr name), ("free", jbool false)])
  | some c =>
      emit (jobj [("query", jstr "freedom"), ("cfg", jstr name), ("free", jbool true),
                  ("cost", jnat (cs.cost c)), ("ctx", cs.ctxJson c),
                  ("ctx_lean", jstr (cs.ctxLean c)),
                  ("admits", jarr ((admitSet adm cs.obs c).map cs.obsJson))])

def emitHole {C O : Type} [DecidableEq O]
    (cs : Case C O) (name : String) (admFree admPinned : C → O → Bool)
    (pins : List (String × (C → O → Bool)) := []) : IO Unit :=
  let free := fun c => cs.legal c
                       && (admitSet admFree cs.obs c).length > 1
                       && (admitSet admFree cs.obs c != admitSet admPinned cs.obs c)
  let pinCtx := if pins.isEmpty then none
                else firstWhere (fun c => free c && pinningAt (pins.map Prod.snd) cs.obs c) cs.ctxs
  match (match pinCtx with | some c => some c | none => firstWhere free cs.ctxs) with
  | none => emit (jobj [("query", jstr "hole"), ("hole", jstr name), ("free", jbool false)])
  | some c =>
      emit (jobj [("query", jstr "hole"), ("hole", jstr name), ("free", jbool true),
                  ("pinning", jbool pinCtx.isSome),
                  ("cost", jnat (cs.cost c)), ("ctx", cs.ctxJson c),
                  ("ctx_lean", jstr (cs.ctxLean c)),
                  ("admits", jarr ((admitSet admFree cs.obs c).map cs.obsJson))])

def emitDeadness {C O : Type}
    (cs : Case C O) (name : String) (adm : C → O → Bool) : IO Unit :=
  match queryDeadness adm cs.obs cs.ctxs cs.legal with
  | none => emit (jobj [("query", jstr "deadness"), ("cfg", jstr name), ("dead", jbool false)])
  | some c =>
      emit (jobj [("query", jstr "deadness"), ("cfg", jstr name), ("dead", jbool true),
                  ("cost", jnat (cs.cost c)), ("ctx", cs.ctxJson c),
                  ("ctx_lean", jstr (cs.ctxLean c))])

def emitSplit {C O : Type} [DecidableEq O]
    (cs : Case C O) (name : String) (cands : List (String × (C → O → Bool))) : IO Unit :=
  match bestSplit cands cs.obs cs.ctxs cs.legal with
  | none => emit (jobj [("query", jstr "split"), ("choice", jstr name), ("splits", jbool false)])
  | some (c, g) =>
      emit (jobj [("query", jstr "split"), ("choice", jstr name), ("splits", jbool true),
                  ("cost", jnat (cs.cost c)), ("ctx", cs.ctxJson c),
                  ("ctx_lean", jstr (cs.ctxLean c)),
                  ("groups", jarr (g.map (fun grp => jarr (grp.map jstr)))),
                  ("width", jnat (splitWidth g)), ("candidates", jnat cands.length)])

def emitDecided {C O : Type}
    (cs : Case C O) (name : String) (adm : C → O → Bool) : IO Unit :=
  emit (jobj [("query", jstr "decided"), ("cfg", jstr name),
              ("determined", jbool (determinedEverywhere adm cs.obs cs.ctxs cs.legal))])

/-! ## Property Checking, Vacuity & Pinning (LeanSpec/Property.lean) -/

structure Property (C O : Type) where
  name  : String
  ante  : C → Bool
  holds : C → O → Bool

def violationAt {C O : Type}
    (adm : C → O → Bool) (p : Property C O) (obs : List O) (c : C) : Option O :=
  if !p.ante c then none
  else (admitSet adm obs c).find? (fun o => !p.holds c o)

def violation {C O : Type}
    (adm : C → O → Bool) (p : Property C O) (obs : List O) (ctxs : List C) (legal : C → Bool)
    : Option (C × O) :=
  let rec go : List C → Option (C × O)
    | [] => none
    | c :: rest =>
        if !legal c then go rest
        else match violationAt adm p obs c with
          | some o => some (c, o)
          | none   => go rest
  go ctxs

def entails {C O : Type}
    (adm : C → O → Bool) (p : Property C O) (obs : List O) (ctxs : List C) (legal : C → Bool) : Bool :=
  (violation adm p obs ctxs legal).isNone

def anteReach {C O : Type}
    (p : Property C O) (ctxs : List C) (legal : C → Bool) : Option C :=
  firstWhere (fun c => legal c && p.ante c) ctxs

def vacuous {C O : Type}
    (p : Property C O) (ctxs : List C) (legal : C → Bool) : Bool :=
  (anteReach p ctxs legal).isNone

def inert {C O : Type}
    (adm : C → O → Bool) (p : Property C O) (obs : List O) (ctxs : List C) (legal : C → Bool) : Bool :=
  ctxs.all (fun c => !legal c || !p.ante c || (admitSet adm obs c).isEmpty)

def survivors {C O : Type}
    (cands : List (String × (C → O → Bool))) (p : Property C O)
    (obs : List O) (ctxs : List C) (legal : C → Bool) : List String :=
  (cands.filter (fun cd => entails cd.2 p obs ctxs legal)).map Prod.fst

inductive PropStatus where
  | vacuousP
  | violatedP
  | pinningP
  | narrowingP
  | independentP
  deriving DecidableEq, Repr

def statusName : PropStatus → String
  | .vacuousP     => "vacuous"
  | .violatedP    => "violated"
  | .pinningP     => "pinning"
  | .narrowingP   => "narrowing"
  | .independentP => "independent"

def classify {C O : Type}
    (cands : List (String × (C → O → Bool))) (p : Property C O)
    (obs : List O) (ctxs : List C) (legal : C → Bool) : PropStatus :=
  if vacuous p ctxs legal then .vacuousP
  else
    let s := survivors cands p obs ctxs legal
    if s.isEmpty then .violatedP
    else if s.length == cands.length then .independentP
    else if s.length == 1 then .pinningP
    else .narrowingP

def allEntailed {C O : Type}
    (adm : C → O → Bool) (ps : List (Property C O))
    (obs : List O) (ctxs : List C) (legal : C → Bool) : Bool :=
  ps.all (fun p => entails adm p obs ctxs legal)

def emitProperty {C O : Type}
    (cs : Case C O) (cfgName : String) (p : Property C O) (adm : C → O → Bool) : IO Unit :=
  match violation adm p cs.obs cs.ctxs cs.legal with
  | none =>
      emit (jobj [("query", jstr "property"), ("property", jstr p.name),
                  ("cfg", jstr cfgName), ("entailed", jbool true)])
  | some (c, o) =>
      emit (jobj [("query", jstr "property"), ("property", jstr p.name),
                  ("cfg", jstr cfgName), ("entailed", jbool false),
                  ("cost", jnat (cs.cost c)), ("ctx", cs.ctxJson c),
                  ("ctx_lean", jstr (cs.ctxLean c)),
                  ("observation", cs.obsJson o),
                  ("admits", jarr ((admitSet adm cs.obs c).map cs.obsJson))])

def emitPropertyVacuity {C O : Type}
    (cs : Case C O) (cfgName : String) (p : Property C O) (adm : C → O → Bool) : IO Unit :=
  match anteReach p cs.ctxs cs.legal with
  | none =>
      emit (jobj [("query", jstr "property_vacuity"), ("property", jstr p.name),
                  ("cfg", jstr cfgName), ("vacuous", jbool true), ("inert", jbool true)])
  | some c =>
      emit (jobj [("query", jstr "property_vacuity"), ("property", jstr p.name),
                  ("cfg", jstr cfgName), ("vacuous", jbool false),
                  ("inert", jbool (inert adm p cs.obs cs.ctxs cs.legal)),
                  ("cost", jnat (cs.cost c)), ("ctx", cs.ctxJson c),
                  ("ctx_lean", jstr (cs.ctxLean c))])

def emitPropertyPin {C O : Type}
    (cs : Case C O) (p : Property C O) (cands : List (String × (C → O → Bool))) : IO Unit :=
  let s := survivors cands p cs.obs cs.ctxs cs.legal
  emit (jobj [("query", jstr "property_pin"), ("property", jstr p.name),
              ("status", jstr (statusName (classify cands p cs.obs cs.ctxs cs.legal))),
              ("candidates", jarr (cands.map (fun cd => jstr cd.1))),
              ("survivors", jarr (s.map jstr)),
              ("n_candidates", jnat cands.length), ("n_survivors", jnat s.length)])

def emitPropertiesDecided {C O : Type}
    (cs : Case C O) (cfgName : String) (adm : C → O → Bool) (ps : List (Property C O)) : IO Unit :=
  emit (jobj [("query", jstr "properties_decided"), ("cfg", jstr cfgName),
              ("n_properties", jnat ps.length),
              ("all_entailed", jbool (allEntailed adm ps cs.obs cs.ctxs cs.legal)),
              ("violated", jarr ((ps.filter (fun p =>
                  !entails adm p cs.obs cs.ctxs cs.legal)).map (fun p => jstr p.name))),
              ("vacuous", jarr ((ps.filter (fun p =>
                  vacuous p cs.ctxs cs.legal)).map (fun p => jstr p.name)))])

/-! ## Systematic Hardware Fuzzing Kernel (Nonlinear / Wide-Width / Multi-Cycle Traces)

Deterministic SplitMix64 PRNG + hardware boundary-biased generators (0, 1, 2^k±1,
MSB-set, all-ones, alternating bitmasks, plus uniform pseudo-random patterns) so
nonlinear datapaths (32x32 multiply, div/mod, CRC, `base + sid * stride`) and deep
multi-cycle traces are systematically tested without hand-picked testbench vectors.
-/

def sm64Next (seed : UInt64) : UInt64 × UInt64 :=
  let z0 := seed + 0x9e3779b97f4a7c15
  let z1 := (z0 ^^^ (z0 >>> 30)) * 0xbf58476d1ce4e5b9
  let z2 := (z1 ^^^ (z1 >>> 27)) * 0x94d049bb133111eb
  let out := z2 ^^^ (z2 >>> 31)
  (z0, out)

def fuzzBool (seed : UInt64) : UInt64 × Bool :=
  let (s', r) := sm64Next seed
  (s', (r &&& 1) == 1)

def fuzzBitVec (w : Nat) (seed : UInt64) : UInt64 × BitVec w :=
  let (s1, sel) := sm64Next seed
  let (s2, raw) := sm64Next s1
  let bucket := sel.toNat % 16
  let val : Nat :=
    if w == 0 then 0
    else
      let maxVal := (1 <<< w) - 1
      let half := 1 <<< (w - 1)
      match bucket with
      | 0 => 0
      | 1 => 1
      | 2 => maxVal
      | 3 => half
      | 4 => if half > 0 then half - 1 else 0
      | 5 => if maxVal > 0 then maxVal - 1 else 0
      | 6 =>
          let shift := raw.toNat % w
          1 <<< shift
      | 7 =>
          let shift := raw.toNat % w
          let p := 1 <<< shift
          if p > 0 then p - 1 else 0
      | 8 => 0x5555555555555555 % (1 <<< w)
      | 9 => 0xAAAAAAAAAAAAAAAA % (1 <<< w)
      | _ => raw.toNat
  (s2, BitVec.ofNat w val)

def fuzzNat (bound : Nat) (seed : UInt64) : UInt64 × Nat :=
  let (s1, sel) := sm64Next seed
  let (s2, raw) := sm64Next s1
  if bound == 0 then (s2, 0)
  else
    let b := sel.toNat % 10
    let v :=
      match b with
      | 0 => 0
      | 1 => if bound > 1 then 1 else 0
      | 2 => bound - 1
      | 3 => bound / 2
      | _ => raw.toNat % bound
    (s2, v)

def fuzzFindFirst {α : Type}
    (trials : Nat) (initSeed : UInt64)
    (gen : UInt64 → UInt64 × α) (pred : α → Bool) : Nat × Option α :=
  let rec go : Nat → UInt64 → Nat → Nat × Option α
    | 0, _, tested => (tested, none)
    | n + 1, s, tested =>
        let (s', x) := gen s
        if pred x then (tested + 1, some x)
        else go n s' (tested + 1)
  go trials initSeed 0

def emitFuzzDifference {C O : Type} [DecidableEq O]
    (name tagA tagB : String) (trials : Nat) (seed : UInt64)
    (gen : UInt64 → UInt64 × C) (legal : C → Bool)
    (evalA evalB : C → O)
    (fmtC : C → String) (fmtO : O → String) : IO Unit :=
  let (tested, hit) := fuzzFindFirst trials seed gen (fun c =>
    legal c && (evalA c != evalB c))
  match hit with
  | none =>
      emit (jobj [("query", jstr "fuzz_difference"), ("choice", jstr name),
                  ("a", jstr tagA), ("b", jstr tagB),
                  ("separated", jbool false), ("trials", jnat tested)])
  | some c =>
      emit (jobj [("query", jstr "fuzz_difference"), ("choice", jstr name),
                  ("a", jstr tagA), ("b", jstr tagB),
                  ("separated", jbool true), ("trials", jnat tested),
                  ("input", jstr (fmtC c)),
                  ("a_out", jstr (fmtO (evalA c))),
                  ("b_out", jstr (fmtO (evalB c)))])

def emitFuzzProperty {C O : Type}
    (propName : String) (trials : Nat) (seed : UInt64)
    (gen : UInt64 → UInt64 × C) (legal : C → Bool)
    (evalC : C → O) (prop : C → O → Bool)
    (fmtC : C → String) (fmtO : O → String) : IO Unit :=
  let (tested, hit) := fuzzFindFirst trials seed gen (fun c =>
    legal c && !prop c (evalC c))
  match hit with
  | none =>
      emit (jobj [("query", jstr "fuzz_property"), ("property", jstr propName),
                  ("violated", jbool false), ("trials", jnat tested)])
  | some c =>
      emit (jobj [("query", jstr "fuzz_property"), ("property", jstr propName),
                  ("violated", jbool true), ("trials", jnat tested),
                  ("input", jstr (fmtC c)),
                  ("output", jstr (fmtO (evalC c)))])

def fuzzRunTrace {S I O : Type}
    (s0 : S) (inps : List I)
    (assume : S → I → Bool) (step : S → I → S × O) : List (S × I × S × O) :=
  let rec go (s : S) : List I → List (S × I × S × O)
    | [] => []
    | i :: rest =>
        if !assume s i then []
        else
          let (s', o) := step s i
          (s, i, s', o) :: go s' rest
  go s0 inps

def fuzzGenList {α : Type} (len : Nat) (gen : UInt64 → UInt64 × α) (seed : UInt64)
    : UInt64 × List α :=
  let rec go : Nat → UInt64 → List α → UInt64 × List α
    | 0, s, acc => (s, acc.reverse)
    | n + 1, s, acc =>
        let (s', x) := gen s
        go n s' (x :: acc)
  go len seed []

def emitFuzzTraceDifference {S I O : Type} [DecidableEq S] [DecidableEq O]
    (name tagA tagB : String) (trials depth : Nat) (seed : UInt64)
    (s0 : S) (genI : UInt64 → UInt64 × I) (assume : S → I → Bool)
    (stepA stepB : S → I → S × O)
    (fmtI : I → String) (fmtO : O → String) : IO Unit :=
  let genTrace := fuzzGenList depth genI
  let diverges : List I → Option (Nat × List I × O × O) := fun inps =>
    let rec walk (k : Nat) (sA sB : S) (prefixRev : List I) : List I → Option (Nat × List I × O × O)
      | [] => none
      | i :: rest =>
          if !assume sA i || !assume sB i then none
          else
            let (sA', oA) := stepA sA i
            let (sB', oB) := stepB sB i
            let pfx := i :: prefixRev
            if oA != oB || sA' != sB' then some (k + 1, pfx.reverse, oA, oB)
            else walk (k + 1) sA' sB' pfx rest
    walk 0 s0 s0 [] inps
  let rec loop : Nat → UInt64 → Nat → Nat × Option (Nat × List I × O × O)
    | 0, _, tested => (tested, none)
    | n + 1, s, tested =>
        let (s', trace) := genTrace s
        match diverges trace with
        | some hit => (tested + 1, some hit)
        | none => loop n s' (tested + 1)
  let (tested, hit) := loop trials seed 0
  match hit with
  | none =>
      emit (jobj [("query", jstr "fuzz_trace_difference"), ("choice", jstr name),
                  ("a", jstr tagA), ("b", jstr tagB),
                  ("separated", jbool false), ("trials", jnat tested), ("depth", jnat depth)])
  | some (k, trace, oA, oB) =>
      emit (jobj [("query", jstr "fuzz_trace_difference"), ("choice", jstr name),
                  ("a", jstr tagA), ("b", jstr tagB),
                  ("separated", jbool true), ("trials", jnat tested), ("depth", jnat k),
                  ("trace", jarr (trace.map (fun i => jstr (fmtI i)))),
                  ("a_out", jstr (fmtO oA)), ("b_out", jstr (fmtO oB))])

def emitFuzzTraceInvariant {S I O : Type}
    (invName : String) (trials depth : Nat) (seed : UInt64)
    (s0 : S) (genI : UInt64 → UInt64 × I) (assume : S → I → Bool)
    (step : S → I → S × O) (inv : S → Bool)
    (fmtI : I → String) (fmtS : S → String) : IO Unit :=
  let genTrace := fuzzGenList depth genI
  let violates : List I → Option (Nat × List I × S) := fun inps =>
    let rec walk (k : Nat) (s : S) (prefixRev : List I) : List I → Option (Nat × List I × S)
      | [] => none
      | i :: rest =>
          if !assume s i then none
          else
            let (s', _) := step s i
            let pfx := i :: prefixRev
            if !inv s' then some (k + 1, pfx.reverse, s')
            else walk (k + 1) s' pfx rest
    walk 0 s0 [] inps
  let rec loop : Nat → UInt64 → Nat → Nat × Option (Nat × List I × S)
    | 0, _, tested => (tested, none)
    | n + 1, s, tested =>
        let (s', trace) := genTrace s
        match violates trace with
        | some hit => (tested + 1, some hit)
        | none => loop n s' (tested + 1)
  let (tested, hit) := loop trials seed 0
  match hit with
  | none =>
      emit (jobj [("query", jstr "fuzz_trace_invariant"), ("invariant", jstr invName),
                  ("violated", jbool false), ("trials", jnat tested), ("depth", jnat depth)])
  | some (k, trace, badS) =>
      emit (jobj [("query", jstr "fuzz_trace_invariant"), ("invariant", jstr invName),
                  ("violated", jbool true), ("trials", jnat tested), ("depth", jnat k),
                  ("trace", jarr (trace.map (fun i => jstr (fmtI i)))),
                  ("bad_state", jstr (fmtS badS))])

end LeanSpec
