#!/bin/sh
# Seamless OFFLINE Texas Hold'em on stock Alpine + Node >= 22.18. Runs INSIDE Alpine (or QEMU).
# Creates game + tests in SCRATCH (not on any host repo); no network; no secrets; no personal info.
# OpenCode itself is NOT offline; THIS generated game is. (Independent of OpenCode; does not claim OpenCode authored it.)
set -eu
SCRATCH="${SCRATCH:-/tmp/aol-poker}"
command -v node >/dev/null || { command -v apk >/dev/null && apk add --no-cache nodejs npm >/dev/null 2>&1 || true; }
command -v node >/dev/null || { echo "need node >=22.18"; exit 1; }
mkdir -p "$SCRATCH"; cd "$SCRATCH"

cat > holdem.mjs <<'GAME'
#!/usr/bin/env node
// OFFLINE Texas Hold'em. No network, no deps, no secrets, no personal info. Node >= 22.18. Alpine + musl safe.
const RANKS=["2","3","4","5","6","7","8","9","T","J","Q","K","A"], SUITS=["c","d","h","s"];
const RV=Object.fromEntries(RANKS.map((r,i)=>[r,i+2])), CATS=["high-card","pair","two-pair","three-of-a-kind","straight","flush","full-house","four-of-a-kind","straight-flush"];
const cardStr=(c)=>`${{T:"10",J:"J",Q:"Q",K:"K",A:"A"}[c.rank]??c.rank}${c.suit}`;
export function makeDeck(){const d=[];for(const s of SUITS)for(const r of RANKS)d.push({rank:r,suit:s,v:RV[r]});return d;}
export function shuffle(deck,rng=Math.random){const a=deck.slice();for(let i=a.length-1;i>0;i--){const j=Math.floor(rng()*(i+1));[a[i],a[j]]=[a[j],a[i]];}return a;}
function straightHigh(u){if(u.length<5)return 0;const a=u.slice();if(a[0]===14)a.push(1);for(let i=0;i+4<a.length;i++)if(a[i]-a[i+1]===1&&a[i+1]-a[i+2]===1&&a[i+2]-a[i+3]===1&&a[i+3]-a[i+4]===1)return a[i];return 0;}
export function evaluate5(cards){
  if(cards.length!==5)throw new Error("evaluate5 needs 5");
  const vs=cards.map(c=>c.v).sort((a,b)=>b-a), flush=cards.every(c=>c.suit===cards[0].suit), counts=new Map();
  for(const v of vs)counts.set(v,(counts.get(v)??0)+1);
  const groups=[...counts.entries()].sort((a,b)=>b[1]-a[1]||b[0]-a[0]), uniq=[...counts.keys()].sort((a,b)=>b-a), sh=straightHigh(uniq);
  if(flush&&sh)return{cat:8,name:"straight-flush",key:[8,sh]};
  if(groups[0][1]===4)return{cat:7,name:"four-of-a-kind",key:[7,groups[0][0],groups[1][0]]};
  if(groups[0][1]===3&&groups[1][1]>=2)return{cat:6,name:"full-house",key:[6,groups[0][0],groups[1][0]]};
  if(flush)return{cat:5,name:"flush",key:[5,...vs]};
  if(sh)return{cat:4,name:"straight",key:[4,sh]};
  if(groups[0][1]===3)return{cat:3,name:"three-of-a-kind",key:[3,groups[0][0],...uniq.filter(v=>v!==groups[0][0]).slice(0,2)]};
  if(groups[0][1]===2&&groups[1]?.[1]===2){const hi=Math.max(groups[0][0],groups[1][0]),lo=Math.min(groups[0][0],groups[1][0]);return{cat:2,name:"two-pair",key:[2,hi,lo,uniq.find(v=>v!==hi&&v!==lo)]};}
  if(groups[0][1]===2)return{cat:1,name:"pair",key:[1,groups[0][0],...uniq.filter(v=>v!==groups[0][0]).slice(0,3)]};
  return{cat:0,name:"high-card",key:[0,...vs]};
}
export function compare(a,b){const k=Math.max(a.key.length,b.key.length);for(let i=0;i<k;i++){const d=(a.key[i]??-1)-(b.key[i]??-1);if(d)return d;}return 0;}
export function evaluate7(cards){
  if(cards.length<5)throw new Error("need >=5");let best=null;const idx=[0,1,2,3,4],n=cards.length;
  while(true){const e=evaluate5(idx.map(i=>cards[i]));if(!best||compare(e,best)>0)best=e;
    let i=4;while(i>=0&&idx[i]===n-5+i)i--;if(i<0)break;idx[i]++;for(let j=i+1;j<5;j++)idx[j]=idx[j-1]+1;}
  return best;
}
export function buildSidePots(players){
  const ps=players.filter(p=>p.contributed>0).sort((a,b)=>a.contributed-b.contributed),pots=[];let prev=0;
  for(const lvl of [...new Set(ps.map(p=>p.contributed))].sort((a,b)=>a-b)){const amt=(lvl-prev)*ps.filter(p=>p.contributed>=lvl).length;
    if(amt>0)pots.push({amount:amt,eligible:ps.filter(p=>p.contributed>=lvl&&!p.folded).map(p=>p.id)});prev=lvl;}
  return pots;
}
function splitPot(amount,winners,oddOrder){const n=winners.length,base=Math.floor(amount/n),rem=amount%n,out=Object.fromEntries(winners.map(w=>[w,base]));
  const ordered=(oddOrder?oddOrder.filter(id=>winners.includes(id)):winners.slice().sort());const ord=ordered.length===n?ordered:winners.slice().sort();
  for(let i=0;i<rem;i++)out[ord[i%n]]+=1;return out;}
export function award(players,community,oddOrder=[]){
  const pots=buildSidePots(players),payouts=Object.fromEntries(players.map(p=>[p.id,0])),detail=[];const total=pots.reduce((s,p)=>s+p.amount,0);
  for(const pot of pots){
    if(pot.eligible.length===0){const contrib=players.filter(p=>p.contributed>0).map(p=>p.id),parts=splitPot(pot.amount,contrib,oddOrder);for(const[id,a]of Object.entries(parts))payouts[id]+=a;detail.push({...pot,refunded:true});continue;}
    let best=null,winners=[];for(const id of pot.eligible){const p=players.find(x=>x.id===id),e=evaluate7([...(p.hole??[]),...community]);
      if(!best||compare(e,best)>0){best=e;winners=[id];}else if(compare(e,best)===0)winners.push(id);}
    const parts=splitPot(pot.amount,winners,oddOrder);for(const[id,a]of Object.entries(parts))payouts[id]+=a;detail.push({...pot,winners,best:best?.name});
  }
  return{pot:total,payouts,detail,conserved:Object.values(payouts).reduce((s,n)=>s+n,0)===total};
}
export function playOfflineHand(playerCount=2,seed=0xC0FFEE,contributed=1){
  if(playerCount<2||playerCount>10)throw new Error("2..10");
  let s=seed>>>0;
  const rng=()=>{s|=0;s=(s+0x6D2B79F5)|0;let t=Math.imul(s^(s>>>15),1|s);t=(t+Math.imul(t^(t>>>7),61|t))^t;return((t^(t>>>14))>>>0)/4294967296;};
  const d=shuffle(makeDeck(),rng);let m=0;const pl=[];
  for(let i=0;i<playerCount;i++)pl.push({id:`P${i+1}`,hole:[d[m++],d[m++]],contributed,folded:false});
  m++;const fl=[d[m++],d[m++],d[m++]];m++;const turn=d[m++];m++;const river=d[m++];const comm=[...fl,turn,river];
  const oddOrder=pl.map(p=>p.id);const result=award(pl,comm,oddOrder);
  return{players:pl.map(p=>({id:p.id,hole:p.hole.map(cardStr)})),community:comm.map(cardStr),...result};
}const isMain=process.argv[1]&&import.meta.url===`file://${process.argv[1].replace(/\\/g,"/")}`;
if(isMain||(process.argv[1]&&process.argv[1].endsWith("holdem.mjs"))){const n=Number(process.argv[2]??2),seed=Number(process.argv[3]??0xC0FFEE);console.log(JSON.stringify(playOfflineHand(n,seed),null,2));}
GAME

cat > holdem.test.mjs <<'TEST'
import test from "node:test";import assert from "node:assert/strict";
import {makeDeck,shuffle,evaluate5,evaluate7,compare,buildSidePots,award,playOfflineHand} from "./holdem.mjs";
const c=(s)=>{const rank=s.length===3?s.slice(0,2):s[0],suit=s[s.length-1],m={"10":"T"},r=m[rank]??rank,v={T:10,J:11,Q:12,K:13,A:14}[r]??Number(r);return{rank:r==="T"?"T":r,suit,v};};
const H=(a)=>a.map(c);
test("52 unique",()=>{const d=makeDeck();assert.equal(d.length,52);assert.equal(new Set(d.map(x=>x.rank+x.suit)).size,52);});
test("shuffle no mutation, permutation, deterministic",()=>{const d=makeDeck(),b=d.map(x=>x.rank+x.suit).join(",");const s=shuffle(d,()=>0.5);assert.equal(d.map(x=>x.rank+x.suit).join(","),b);assert.equal(new Set(s.map(x=>x.rank+x.suit)).size,52);});
test("royal+SF",()=>{assert.equal(evaluate5(H(["Ac","Kc","Qc","Jc","Tc"])).cat,8);assert.equal(evaluate5(H(["9h","8h","7h","6h","5h"])).cat,8);});
test("quads>FH",()=>{assert.ok(compare(evaluate5(H(["Ac","Ad","Ah","As","Kc"])),evaluate5(H(["Kc","Kd","Kh","Ac","As"])))>0);});
test("FH",()=>{const e=evaluate5(H(["Ac","Ad","Ah","Kc","Kd"]));assert.equal(e.cat,6);assert.deepEqual(e.key,[6,14,13]);});
test("flush>straight",()=>{assert.ok(compare(evaluate5(H(["Ac","Tc","8c","5c","2c"])),evaluate5(H(["9c","8d","7h","6s","5c"])))>0);});
test("wheel",()=>{const e=evaluate5(H(["Ac","2d","3h","4s","5c"]));assert.equal(e.cat,4);assert.equal(e.key[1],5);});
test("wheel SF",()=>{const e=evaluate5(H(["Ah","2h","3h","4h","5h"]));assert.equal(e.cat,8);assert.equal(e.key[1],5);});
test("trips kickers",()=>{assert.deepEqual(evaluate5(H(["Ac","Ad","Ah","Kc","Qd"])).key,[3,14,13,12]);});
test("two-pair",()=>{assert.deepEqual(evaluate5(H(["Ac","Ad","Kc","Kd","Qh"])).key,[2,14,13,12]);});
test("pair kickers",()=>{assert.deepEqual(evaluate5(H(["Ac","Ad","Kc","Qd","Jh"])).key,[1,14,13,12,11]);});
test("evaluate7 best5",()=>{assert.equal(evaluate7(H(["Ah","Kh","Qh","Jh","Th","2c","3d"])).cat,8);assert.equal(evaluate7(H(["2h","4h","6h","8h","Th","Ac","Kc"])).cat,5);});
test("side pots",()=>{const p=buildSidePots([{id:"A",contributed:100,folded:false},{id:"B",contributed:200,folded:false},{id:"C",contributed:200,folded:true},{id:"D",contributed:50,folded:true}]);assert.equal(p.reduce((s,x)=>s+x.amount,0),550);assert.equal(p.length,3);assert.ok(!p.flatMap(x=>x.eligible).includes("C"));});
test("tie+odd chip+conserved",()=>{const comm=H(["Ac","Kd","Qh","Js","9c"]);const r=award([{id:"A",hole:H(["2c","3d"]),contributed:2,folded:false},{id:"B",hole:H(["2h","3s"]),contributed:1,folded:false}],comm,["A","B"]);assert.equal(r.conserved,true);assert.equal(r.pot,3);assert.equal(r.payouts.A,2);assert.equal(r.payouts.B,1);});
test("winner+folded+conserved",()=>{const comm=H(["Ac","Kd","Qh","Js","9c"]);const r=award([{id:"A",hole:H(["As","Ah"]),contributed:5,folded:false},{id:"B",hole:H(["2c","3d"]),contributed:5,folded:false},{id:"C",hole:H(["Kc","Kd"]),contributed:5,folded:true}],comm,["A","B","C"]);assert.equal(r.conserved,true);assert.equal(r.payouts.A,15);});
test("short-stack main pot",()=>{const comm=H(["Ac","Kd","Qh","Js","9c"]);const r=award([{id:"A",hole:H(["As","Ah"]),contributed:5,folded:false},{id:"B",hole:H(["Kc","Kh"]),contributed:20,folded:false},{id:"C",hole:H(["Qc","Qd"]),contributed:20,folded:false}],comm,["A","B","C"]);assert.equal(r.conserved,true);assert.ok(r.payouts.A>=15);});
test("offline hand deterministic+conserved+no dup",()=>{const a=playOfflineHand(3,12345),b=playOfflineHand(3,12345);assert.deepEqual(a,b);assert.equal(a.conserved,true);assert.equal(a.community.length,5);const all=[...a.community,...a.players.flatMap(p=>p.hole)];assert.equal(new Set(all).size,all.length);});
test("OFFLINE: no network in game source",async()=>{const fs=await import("node:fs");const src=fs.readFileSync(new URL("./holdem.mjs",import.meta.url),"utf8");assert.ok(!/https?:\/\/|from ["']net["']|require\(["']net|fetch\(|child_process/.test(src));});
TEST

echo "== generated inside Alpine scratch: $SCRATCH =="
node --check holdem.mjs
node --test holdem.test.mjs
echo "== offline run (no network) =="
node holdem.mjs 3 12345 | head -20
echo "POKER-OK"
