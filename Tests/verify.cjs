const vm=require('node:vm'), fs=require('node:fs'), assert=require('node:assert/strict');
const context=vm.createContext({});
for(const f of ['sgp4','orbit'])vm.runInContext(fs.readFileSync('Resources/'+f+'.txt','utf8'),context);
const all=JSON.parse(fs.readFileSync(process.argv[2] || 'Resources/seed.json'));
let count=0;
for(const sat of all) {
 const t=Date.parse(sat.EPOCH+'Z')/1000;
 const run=(time,forecast=false)=>JSON.parse(context.solve(JSON.stringify(sat),19.5,-98.88,2240,time,forecast));
 const p=run(t);
 assert.ok(p.az>=0&&p.az<=360&&Math.abs(p.el)<=90&&p.alt>0&&p.km>0&&Math.abs(p.rate)<15);
 if([25544,20580,39084,25994,27424,27607].includes(sat.NORAD_CAT_ID)){
   const a=run(t,true);
   assert.equal(a.path.length,97);
   assert.ok(a.passes.length>0);
   for(const x of a.passes){
     assert.ok(x.stop>x.start&&x.peak>=0);
     if(x.start>t) assert.ok(Math.abs(run(x.start).el)<0.02);
     if(!x.open) assert.ok(Math.abs(run(x.stop).el)<0.02);
   }
   console.log(sat.OBJECT_NAME,a.passes.length,'passes');
 }
 count++;
}
console.log(count,'SGP4 solutions OK');
