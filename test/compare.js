// the same months through Sajilha's own payMonth and through Dawami's: must agree
process.env.TZ='Asia/Beirut';const fs=require('fs'),vm=require('vm');
const S=fs.readFileSync('/home/claude/qurati-cloud/sajilha/index.html','utf8'),A=fs.readFileSync(__dirname+'/../app.js','utf8');
const cut=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b));
const old=vm.createContext({Date});vm.runInContext(`var D={},EV=[],DAY=864e5;var N=x=>x;var day0=()=>TODAY;var ymd=t=>{const d=new Date(t);return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0')};var mKey=t=>ymd(t).slice(0,7);var R=()=>89500;var conv=a=>a;var bkList=(k,f,t)=>EV.filter(x=>x.t>=f&&x.t<t);
${cut(S,'const DEF_DAYS','const myEmp')}${cut(S,'const hm2m','const m2hm')}${cut(S,'const evOf','// (an event')}${cut(S,'function payMonth','// where the phone is')};this.go=(e,m,ev,att,today)=>{EV=ev;D.att=att;TODAY=today;return payMonth(e,m)}`,old);
const nw=vm.createContext({Date});vm.runInContext(cut(A,'const wday','const DN')+cut(A,'function termsOf','const netT')+';this.go=month',nw);
const rnd=n=>Math.floor(Math.random()*n);let bad=0,T=3000;
for(let i=0;i<T;i++){const m='2026-'+['09','10','11'][rnd(3)],nd=new Date(2026,+m.slice(5),0).getDate(),days=[0,1,2,3,4,5,6].filter(()=>rnd(4)),st=420+rnd(120),en=st+240+rnd(300),ot=!rnd(2),mode=rnd(2)?'min':'q15',grace=rnd(15),tc=rnd(2)?'USD':'LBP',sal=300+rnd(900),trans=rnd(5);if(!days.length)continue;
 const h=x=>String(Math.floor(x/60)).padStart(2,'0')+':'+String(x%60).padStart(2,'0'),oe=[],ne=[],leave=[],nd_=[],waive={},adv=[],nadv=[],last=rnd(2)?nd:1+rnd(nd),today=`${m}-${String(last).padStart(2,'0')}`;
 for(let d=1;d<=last;d++){const ds=`${m}-${String(d).padStart(2,'0')}`,f=new Date(2026,+m.slice(5)-1,d).getTime(),k=rnd(10);const y={e:'e',d:ds,leave:null,waived:false};
  if(k===0)continue;if(k===1){const p=rnd(2);leave.push({e:'e',d:ds,k:p?'paid':'unpaid'});y.leave=p?'paid':'unpaid';nd_.push(y);continue}
  const a=st-20+rnd(80),b=en-60+rnd(120),at=(x,q)=>{const z=new Date(f);z.setHours(Math.floor(x/60),x%60,0,0);oe.push({id:ds+q,w:'e',k:q,t:z.getTime()});ne.push({e:'e',k:q,d:ds,m:x})};at(a,'in');if(k!==2)at(b,'out');if(k===3){waive['e_'+ds]=1;y.waived=true;nd_.push(y)}}
 if(rnd(2)){const v=10+rnd(90);adv.push({e:'e',a:v,c:'USD',t:new Date(2026,+m.slice(5)-1,1,12).getTime()});nadv.push({e:'e',a:v,d:m+'-01'})}
 const O=old.go({id:'e',days,start:h(st),end:h(en),sal,cur:'USD',trans,tc,ot},m,oe,{emps:[],waive,leave,adv,grace,mode},new Date(today+'T00:00').getTime());
 const W=nw.go({id:'e',from:'2026-01-01',active:true,terms:{'2026-01':{sal,cur:'USD',trans,tc,days,start:st,end:en,ot}}},{month:m,today,now:1439,ev:ne,days:nd_,adv:nadv,org:{grace,mode}});
 for(const k of ['net','ded','otPay','late','early','abs','att','trans','adv','forgot'])if(Math.abs(O[k]-(k==='abs'?W.rows.filter(r=>r.st==='abs'&&!r.y.leave).length:W[k]))>.001){bad++;if(bad<4)console.log(m,k,O[k],W[k]);break}}
console.log('compared',T,'random months; different:',bad);
