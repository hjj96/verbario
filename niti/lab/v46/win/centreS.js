// centre a level's moments inside their all-sparks windows: node centreS.js id "t2a,t2b,..." "t3a,..."  (actions 2 and 3 of the solution)
const F=require('../fix/fixlib.js');const id=process.argv[2];const lv=F.byId(id);
const A=process.argv[3].split(',').map(Number), B=process.argv[4].split(',').map(Number);
const all=(sol)=>{try{return F.trun(lv,sol,lv.size?18:12).all}catch(e){return false}};
function half(sol,k){ // contiguous all-sparks extent around action k (step 0.02, up to 0.3 each side)
  let L=0,R=0; for(let d=0.02;d<=0.3;d+=0.02){const S=F.clone(sol);S[k][0]=+(sol[k][0]-d).toFixed(2);if(!all(S))break;L=d;}
  for(let d=0.02;d<=0.3;d+=0.02){const S=F.clone(sol);S[k][0]=+(sol[k][0]+d).toFixed(2);if(!all(S))break;R=d;}
  return Math.min(L,R);}
let best=null;
for(const a of A)for(const b of B){const sol=F.clone(lv.solution);sol[1][0]=a;sol[2][0]=b;if(!all(sol)){console.log(a,b,'fails');continue;}
  const h=[0,1,2].map(k=>half(sol,k));const m=Math.min(...h);console.log(a,b,'half',h.map(x=>x.toFixed(2)).join(' '),'min',m.toFixed(2));
  if(!best||m>best.m)best={m,sol};}
console.log('best',best&&best.m.toFixed(2),JSON.stringify(best&&best.sol));
