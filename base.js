"use strict";
const LOCAL=/^(localhost|127\.0\.0\.1)$/.test(location.hostname),SB=LOCAL?location.origin:'https://hbphgrwtepxlcloudvpm.supabase.co',SBK='eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImhicGhncnd0ZXB4bGNsb3VkdnBtIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY5ODk0NjEsImV4cCI6MjExMjU2NTQ2MX0.LqaGunO1eK5WZVRHZL3YTVVgfTu8uh6nFIUJjlA5BwM';
const HOME=location.origin+location.pathname.replace(/[^/]*$/,'');
const $=(s,r=document)=>r.querySelector(s),$$=(s,r=document)=>[...r.querySelectorAll(s)];
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const LS={get(k){try{return JSON.parse(localStorage.getItem('dw.'+k))}catch(e){return null}},set(k,v){try{v==null?localStorage.removeItem('dw.'+k):localStorage.setItem('dw.'+k,JSON.stringify(v))}catch(e){}}};
const uid=()=>crypto.randomUUID?crypto.randomUUID():'10000000-1000-4000-8000-100000000000'.replace(/[018]/g,c=>(+c^crypto.getRandomValues(new Uint8Array(1))[0]&15>>+c/4).toString(16));
async function rpc(f,a){let r;const c=new AbortController(),t=setTimeout(()=>c.abort(),20000);
 try{r=await fetch(SB+'/rest/v1/rpc/'+f,{method:'POST',signal:c.signal,headers:{apikey:SBK,Authorization:'Bearer '+SBK,'Content-Type':'application/json'},body:JSON.stringify(a||{})})}catch(e){throw new Error('offline')}finally{clearTimeout(t)}
 const x=await r.text();let j=null;try{j=x?JSON.parse(x):null}catch(e){}if(r.status>=500&&!(j&&j.message))throw new Error('offline');if(!r.ok)throw new Error(j&&j.message||'bad');return j}
const ERR={offline:'ما في إنترنت. جرّب بعد شوي.',denied:'الرقم أو كلمة السر مش صح.',wait:'محاولات كتير غلط. انطر ١٠ دقائق وجرّب.',name:'اكتب الاسم.',phone:'رقم التلفون مش كامل.',short:'كلمة السر بدها 6 أحرف أو أرقام عالأقل.',taken:'هالرقم مسجّل من قبل.',code:'الرمز مش صح. اطلب رابط جديد من المدير.',mcode:'الكود مش صح. تأكّد منه أو احكينا.',first:'أول مرة؟ فوت بالكود لتختار كلمة السر.',locked:'الاشتراك موقوف لعدم الدفع.',short8:'كلمة السر بدها 8 أحرف أو أرقام عالأقل.',amount:'اكتب مبلغ صحيح.',active:'وقّف المؤسسة أول.',pin:'الرقم السري مش صح.',time:'الوقت مش مظبوط. تأكّد من ساعة التلفون.',daycode:'رمز اليوم مش صح.',noloc:'ما قدرنا نحدّد مكانك.',noplace:'المدير بعد ما حدّد مكان الشغل. احكيه يحدّده لتقدر تسجّل.',far:'إنت بعيد عن مكان الشغل.',already:'إنت مسجّل دخول من قبل.',notin:'ما في تسجيل دخول قبل هالخروج. احكي المدير يصلّحها.',wrong:'كلمة السر القديمة مش صح.',future:'هالنهار بعد ما إجا.',dates:'التواريخ مش مظبوطة.',many:'وصلت للحد الأقصى: 300 موظف.'};
const errT=e=>ERR[e.message||e]||'ما زبطت. جرّب مرة تانية.';
// Arabic counting: 1 / 2 / 3-10 / 11-99 / 100
const cnt=(n,o,t,p,a)=>{n=Math.round(n);const r=n%100;return n===1?o:n===2?t:r>=3&&r<=10?n+' '+p:r>=11?n+' '+a:n+' '+o.split(' ')[0]};
const mins=n=>{n=Math.round(n);if(n<60)return cnt(n,'دقيقة','دقيقتان','دقائق','دقيقة');const h=Math.floor(n/60),m=n%60;return cnt(h,'ساعة','ساعتان','ساعات','ساعة')+(m?' و'+cnt(m,'دقيقة','دقيقتان','دقائق','دقيقة'):'')};
const daysT=n=>n?cnt(n,'يوم واحد','يومان','أيام','يومًا'):'0';
const hm=m=>{m=((Math.round(m)%1440)+1440)%1440;return String(Math.floor(m/60)).padStart(2,'0')+':'+String(m%60).padStart(2,'0')};
const N=s=>`<span class="num">${esc(s)}</span>`;
const h2m=s=>{const [h,m]=s.split(':');return +h*60+ +m};
const dg=s=>String(s??'').replace(/[٠-٩]/g,d=>'٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/[۰-۹]/g,d=>'۰۱۲۳۴۵۶۷۸۹'.indexOf(d)).replace(/٫/g,'.').replace(/[٬,\s]/g,'');
const amt=s=>{const v=parseFloat(dg(s));return v>0&&isFinite(v)?v:0};
const money=(v,c)=>{const s=v<0?'-':'';v=Math.abs(v);return c==='LBP'?s+(Math.round(v/1000)*1000).toLocaleString('en-US')+' ل.ل':s+'$'+v.toLocaleString('en-US',{maximumFractionDigits:2,minimumFractionDigits:Math.round(v*100)%100?2:0})};
const M=(v,c)=>c==='LBP'?`<span style="white-space:nowrap">${money(v,c)}</span>`:N(money(v,c));
const D=(d,o)=>new Date(d+'T12:00:00Z').toLocaleDateString('ar-LB-u-nu-latn',{timeZone:'UTC',...o});
const dLong=d=>D(d,{weekday:'long',day:'numeric',month:'long'}),dShort=d=>D(d,{weekday:'long',day:'numeric',month:'long'}),mName=m=>D(m+'-01',{month:'long',year:'numeric'});
const wday=d=>new Date(d+'T12:00:00Z').getUTCDay(),addD=(d,n)=>new Date(Date.parse(d+'T12:00:00Z')+n*864e5).toISOString().slice(0,10);
const addM=(m,n)=>{const x=new Date(m+'-15T12:00:00Z');x.setUTCMonth(x.getUTCMonth()+n);return x.toISOString().slice(0,7)};
const DN=['الأحد','الإثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت'],RS={sick:'مرض',family:'ظرف عائلي',leave:'إجازة',other:'سبب آخر'};
const waNum=p=>{let s=dg(p).replace(/\D/g,'').replace(/^00/,'');if(!s)return'';if(s.replace(/^0/,'').length<=8)s='961'+s.replace(/^0/,'');return s};
const wa=(p,t)=>`https://wa.me/${waNum(p)}?text=${encodeURIComponent(t)}`;
let TT;const toast=t=>{const x=$('#toast');x.textContent=t;x.hidden=false;clearTimeout(TT);TT=setTimeout(()=>x.hidden=true,3500)};
const credit='<p class="credit"><b>ومضة</b> · Developed by <a href="https://wamdah.ca" target="_blank" rel="noopener">wamdah.ca</a></p>';
const dlg=$('#dlg');
function sheet(title,body,wire){dlg.innerHTML=`<div class="dh"><h2>${esc(title)}</h2><button type="button" data-x>إغلاق</button></div>${body}`;$('[data-x]',dlg).onclick=()=>dlg.close();dlg.onclose=null;if(!dlg.open)dlg.showModal();dlg.scrollTop=0;wire&&wire(dlg)}
dlg.addEventListener('click',e=>{if(e.target===dlg){const r=dlg.getBoundingClientRect();if(e.clientY<r.top)dlg.close()}});
// run an action from a button: no double taps, errors shown in words
async function busy(b,f,out){if(b.disabled)return;b.disabled=true;if(out)out.textContent='';try{await f()}catch(e){if(e.message==='denied'&&ME&&!$('#lf'))return signedOut();out?out.textContent=errT(e):toast(errT(e))}finally{b.disabled=false}}
const sure=(b,t)=>{if(b.dataset.s)return true;b.dataset.s=1;b.textContent=t;return false};

/* ---------- what the admin can change from his page: the WhatsApp number, the messages and every fixed text ---------- */
let PUB=LS.get('pub')||{wa:'96181571456',texts:{}};
const TPL={
 'm:emp':['رسالة الموظف (رابط التسجيل)','مرحبا {الاسم}\nهيدا رابط تسجيل دوامك بـ {المؤسسة}:\n{الرابط}\n1. افتح الرابط واختار رقم سري من 4 أرقام.\n2. لما توصل اضغط «سجّل دخول».\n3. لما تخلّص اضغط «سجّل خروج».\n4. إذا بدك تغيب اضغط «بدي غيب».'],
 'm:boss':['رسالة المدير (الكود)','مرحبا {الاسم}\nصار حساب {المؤسسة} جاهز على دوامي.\nالكود تبعك: {الكود}\n1. افتح هالرابط:\n{الرابط}\n2. اختار كلمة سر.\n3. حدّد مكان الشغل وزيد موظفينك.'],
 'm:paid':['إيصال الدفعة','مرحبا {الاسم}\nوصلتنا دفعة {المبلغ} عن اشتراك {المؤسسة} بدوامي ({المدة}).\nالباقي عليك: {الباقي}\nشكرًا إلك.'],
 'm:due':['تذكير بالدفع','مرحبا {الاسم}\nباقي {الباقي} على اشتراك {المؤسسة} بدوامي.\nفيك تتواصل معنا لنرتّب الدفع.'],
 'm:agent':['رسالة عضو الفريق الجديد','مرحبا {الاسم}\nصار حسابك بفريق دوامي جاهز.\nافتح هالرابط:\n{الرابط}\nرقم الدخول: {الدخول}\nكلمة السر: {كلمة_السر}'],
 'm:agentpay':['رسالة حساب عضو الفريق','مرحبا {الاسم}\nانسجّل {المبلغ} بحسابك مع دوامي ({النوع}).\nرصيدك هلّق: {الرصيد}']};
const msg=(k,v)=>String(PUB.texts[k]||TPL[k][1]).replace(/\{([^{}]+)\}/g,(m,x)=>v[x]!=null?v[x]:m);
const swap=n=>{if(n.nodeType===3){const k=n.nodeValue.trim(),v=k&&!k.startsWith('m:')&&Object.hasOwn(PUB.texts,k)&&PUB.texts[k];if(v)n.nodeValue=n.nodeValue.replace(k,()=>v)}else if(n.nodeType===1&&!n.closest('[data-raw]')){if(n.placeholder){const v=PUB.texts[n.placeholder];if(v)n.placeholder=v}n.childNodes.forEach(swap)}};
new MutationObserver(l=>{if(Object.keys(PUB.texts).length)for(const m of l)m.addedNodes.forEach(swap)}).observe(document.body,{childList:true,subtree:true});
const pub=()=>rpc('dw_pub').then(p=>{if(!p)return false;const ch=JSON.stringify(p)!==JSON.stringify(PUB);PUB=p;LS.set('pub',p);return ch}).catch(()=>false);
