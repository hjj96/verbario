// like centreS.js but over explicit (t2,t3) pairs: node centreS2.js id "a:b,a:b,..."
const F=require('../fix/fixlib.js');const id=process.argv[2];const lv=F.byId(id);
const P=process.argv[3].split(',').map(s=>s.split(':').map(Number));
const all=(sol)=>{try{return F.trun(lv,sol,lv.size?18:12).all}catch(e){return false}};
function half(sol,k){let L=0,R=0;for(let d=0.02;d<=0.3;d+=0.02){const S=F.clone(sol);S[k][0]=+(sol[k][0]-d).toFixed(2);if(!all(S))break;L=d;}
  for(let d=0.02;d<=0.3;d+=0.02){const S=F.clone(sol);S[k][0]=+(sol[k][0]+d).toFixed(2);if(!all(S))break;R=d;}return Math.min(L,R);}
for(const [a,b] of P){const sol=F.clone(lv.solution);sol[1][0]=a;sol[2][0]=b;if(!all(sol)){console.log(a,b,'fails');continue;}
  const h=[0,1,2].map(k=>half(sol,k));console.log(a,b,'gap',(b-a).toFixed(2),'half',h.map(x=>x.toFixed(2)).join(' '),'min',Math.min(...h).toFixed(2));}
