// try each golden-string mark in place of the one in the solution: node marks.js id
const F=require('../fix/fixlib.js');const id=process.argv[2];const lv=F.byId(id);
const s=lv.solution;
const H=(lv.harps||[])[0]; const ms=(process.argv[3]?process.argv[3].split(",").map(Number):(H?H.d:[20,40,60]));
for (const m of ms) {
  const sol=s.map(a=>[a[0],a[1].map(x=>typeof x==='string'&&/^g\d=/.test(x)?x.replace(/=\d+/,'='+m):x)]);
  const r=F.trun(lv,sol,12); console.log(id,'mark',m,'safe',r.safe,'all',r.all);
}
