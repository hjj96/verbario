// why does a level fail harden's base constraints?  node why.js file.json
const fs=require('fs');const F=require('../fix/fixlib.js');const H=require('./hardlib.js');
for (const f of process.argv.slice(2)) {
  const lv=JSON.parse(fs.readFileSync(f,'utf8'));
  const r=F.trun(lv,lv.solution,lv.size?18:12);
  const s=lv.solution;const gaps=s.map((a,k)=>+(a[0]-(k?s[k-1][0]:0)).toFixed(2));
  const c=F.centre(lv,lv.solution);
  const h=H.hardness(lv);
  console.log(lv.id,'safe',r.safe,'all',r.all,'t',r.t.toFixed(2),'gaps',gaps,'centre',c?JSON.stringify(c.sol):null,'layout',F.layout().check(lv).length,JSON.stringify(h));
}
