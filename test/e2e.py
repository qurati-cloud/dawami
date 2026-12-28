import subprocess,datetime as dt,json
from zoneinfo import ZoneInfo
from playwright.sync_api import sync_playwright
Z=ZoneInfo('Asia/Beirut');now=dt.datetime.now(Z);U='http://localhost:8123/'
def sql(q):return subprocess.run(['psql','-h','/tmp/dwpg','-p','5599','-U','postgres','-d','dw','-qAt','-v','ON_ERROR_STOP=1','-c',q],capture_output=True,text=True,check=True).stdout.strip()
def ok(n,c,x=''):
    print(('PASS ' if c else 'FAIL ')+n,x if not c else '')
hh=lambda m:'%02d:%02d'%divmod(m%1440,60)
nm=now.hour*60+now.minute;st=max(0,nm-42);en=min(1439,nm+300)
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/opt/pw-browsers/chromium' if False else None)
    errs=[]
    def ctx(lat,lng,**k):
        c=b.new_context(viewport={'width':390,'height':844},device_scale_factor=2,locale='ar',geolocation={'latitude':lat,'longitude':lng,'accuracy':12},permissions=['geolocation'],timezone_id=k.get('tz','Asia/Beirut'))
        c.route('**/*googleapis*/**',lambda r:r.abort())
        g=c.new_page();g.set_default_timeout(8000);g.on('pageerror',lambda e:errs.append(str(e)));return c,g
    bc,B=ctx(33.89,35.50,tz='America/Toronto')   # the manager looks from Canada
    tc,TM=ctx(33.89,35.5,tz='America/Toronto')
    TM.goto(U+'admin.html');TM.fill('#a','boss@example.com');TM.fill('#b','wrong-pass');TM.click('#lf .btn');TM.wait_for_function("document.querySelector('.err').textContent.length>3");ok('admin wrong password refused',sql('select count(*) from dw_tsess')=='0')
    TM.fill('#b','admin-test-pass');TM.click('#lf .btn');TM.wait_for_selector('.stats')
    TM.click('nav [data-t=team]');TM.click('#add');TM.fill('#gf2 #n','هادي منصور');TM.fill('#p','71222333');TM.fill('#w','agent-pass');TM.click('#gf2>.btn');TM.wait_for_selector('#cp');TM.click('[data-x]')
    gc,G=ctx(33.89,35.5);G.goto(U+'team.html');G.fill('#a','71 222 333');G.fill('#b','agent-pass');G.click('#lf .btn');G.wait_for_selector('.clock');ok('agent sees only two tabs',G.locator('nav button').count()==2)
    G.click('#add');G.fill('#of #n','محل أبو علي');G.fill('#w','علي ناصر');G.fill('#p','٠٣ ١٢٣ ٤٥٦');G.fill('#g','صيدا');G.click('#of>.btn');G.wait_for_selector('.code');mc=G.inner_text('.code').strip();G.screenshot(path='test/t1.png');href=G.get_attribute('dialog a','href');import urllib.parse as up;ok('code message',mc in up.unquote(href) and '#m='+mc in up.unquote(href),up.unquote(href))
    B.goto(U);B.screenshot(path='test/s0.png');B.click('text=أنا المدير');B.screenshot(path='test/t2.png');B.click('text=معي كود');B.fill('#a','WRONG222');B.click('#lf .btn');B.wait_for_function("document.querySelector('.err').textContent.includes('الكود')")
    B.fill('#a',mc.lower());B.click('#lf .btn');B.wait_for_selector('#p');B.fill('#p','secret1');B.screenshot(path='test/t3.png');B.click('#jf .btn');B.wait_for_selector('#add')
    ok('no self sign-up',B.evaluate("rpc('dw_signup',{p_name:'x',p_phone:'71000000',p_pass:'secret1',p_tz:'Asia/Beirut'}).then(()=>1).catch(()=>0)")==0)
    def add(n,sal,tr=''):
        B.click('nav [data-t=team]');B.click('#add');B.fill('#ef #n',n);B.fill('#ph','70123456');B.fill('#s',hh(st));B.fill('#x',hh(en));B.fill('#sl',sal);B.fill('#tr',tr)
        d=(now.weekday()+1)%7
        for i in range(7):
            x=B.locator(f'[data-w="{i}"]')
            if x.get_attribute('aria-pressed')=='false':x.click()
        B.click('#ef>.btn');B.wait_for_selector('#mo')
    add('سامر حداد','620','3');B.screenshot(path='test/s1.png');href=B.get_attribute('dialog a','href');B.click('[data-x]')
    add('ريم خوري','٣٠٬٠٠٠٬٠٠٠');B.click('[data-x]')
    B.click('nav [data-t=today]');B.click('#loc');B.wait_for_function("!document.querySelector('#loc')")
    ok('location set',sql('select radius||\' \'||(lat is not null) from dw_orgs')=='100 true')
    code=sql("select code from dw_emps where name like 'سامر%'");ok('invite has code',code in href)
    sql('update dw_orgs set lat=null');
    ec,E=ctx(33.8901,35.5001);E.goto(U+'#e='+code);E.wait_for_selector('#p');E.screenshot(path='test/s2.png');E.fill('#p','1234');E.click('#jf .btn');E.wait_for_selector('#pu');E.screenshot(path='test/s3.png')
    E.click('#pu');E.fill('#p','1234');E.wait_for_function("document.querySelector('.clock .msg').textContent.includes('حدّد مكان')");ok('no workplace set: cannot clock',sql('select count(*) from dw_events')=='0')
    B.click('nav [data-t=team]');B.click('nav [data-t=set]');B.fill('#gx','33.8900, 35.5000');B.click('#gf .btn');B.wait_for_timeout(800);ok('place pasted from maps',sql('select lat from dw_orgs')=='33.89');E.reload();E.wait_for_selector('#pu')
    E.click('#pu');E.wait_for_selector('#p');E.fill('#p','9999');E.wait_for_function("document.querySelector('#pf .err')?.textContent.includes('مش صح')");ok('wrong pin refused',sql('select count(*) from dw_events')=='0')
    E.fill('#p','1234');E.wait_for_selector('#wf');E.screenshot(path='test/s4.png');ok('late asks why','تأخرت' in E.inner_text('dialog h2'),E.inner_text('dialog h2'));E.fill('#w','زحمة سير');E.click('#wf .btn');E.wait_for_selector('.punch.out');E.wait_for_timeout(600);E.screenshot(path='test/s5.png',full_page=True)
    ok('one event, gps',sql("select k||how||off from dw_events")=='ingpsfalse',sql("select k||how||off from dw_events"))
    # far away
    ec.set_geolocation({'latitude':33.95,'longitude':35.60,'accuracy':10});E.wait_for_timeout(300);E.click('#pu');E.fill('#p','1234');E.wait_for_selector('#cf');E.screenshot(path='test/s6.png');E.fill('#c','000000');E.click('#cf .btn');E.wait_for_function("document.querySelector('#cf .err')?.textContent.includes('رمز')")
    B.click('nav [data-t=set]');B.wait_for_selector('.code');dc=B.inner_text('.code').strip();B.screenshot(path='test/s7.png',full_page=True)
    E.fill('#c',dc);E.click('#cf .btn');E.wait_for_selector('#wf');E.click('#no');E.wait_for_selector('.punch:not(.out)');ok('day code works',sql("select string_agg(k||how,',' order by t) from dw_events")=='ingps,outcode',sql("select string_agg(k||how,',') from dw_events"))
    # offline
    ec.set_geolocation({'latitude':33.89,'longitude':35.5,'accuracy':10});ec.set_offline(True);E.wait_for_timeout(200);E.click('#pu');E.fill('#p','1234');E.wait_for_selector('.punch.out');E.wait_for_timeout(300);ok('offline kept on phone',E.evaluate("JSON.parse(localStorage['dw.q']).length")==1);E.screenshot(path='test/s8.png')
    ec.set_offline(False);E.wait_for_timeout(2500);ok('offline went up',sql("select count(*) from dw_events where off")=='1');ok('queue empty',E.evaluate("JSON.parse(localStorage['dw.q']||'[]').length")==0)
    # absence
    E.click('#ab');E.wait_for_selector('#af');E.screenshot(path='test/s9.png');t=(now+dt.timedelta(days=2)).date().isoformat();E.fill('#f',t);E.fill('#t',t);E.fill('#o','موعد دكتور');E.click('#af .btn[class=btn]');E.wait_for_selector('[data-ca]')
    # history (only for a fuller picture): pretend they joined at the start of the month
    m0=now.date().replace(day=1);sql(f"update dw_emps set from_d='{m0}'")
    i=0;d=m0
    while d<now.date():
        i+=1
        for n,k in (('سامر%',5),('ريم%',7)):
            if i%k==0:continue
            a=st+(33 if i%4==0 else -3);z=en+(-50 if i%6==0 else 2)
            sql(f"insert into dw_events select gen_random_uuid(),id,'in',('{d}'::timestamp+interval '{a} min') at time zone 'Asia/Beirut','{d}',{a},'gps' from dw_emps where name like '{n}'; insert into dw_events select gen_random_uuid(),id,'out',('{d}'::timestamp+interval '{z} min') at time zone 'Asia/Beirut','{d}',{z},'gps' from dw_emps where name like '{n}'")
        d+=dt.timedelta(days=1)
    B.reload();B.wait_for_selector('[data-p]');B.screenshot(path='test/s10.png',full_page=True);ok('two decisions waiting',B.locator('[data-a=paid],[data-a=waive]').count()==2)
    B.click('[data-a=waive]');B.wait_for_function("document.querySelectorAll('[data-a=waive]').length===0");B.click('[data-a=paid]');B.wait_for_function("document.querySelectorAll('[data-p]').length===0");ok('decisions saved',sql("select count(*) from dw_days where waived or leave='paid'")=='2')
    B.click('nav [data-t=month]');B.wait_for_selector('#pr');B.screenshot(path='test/s11.png',full_page=True);B.locator('main [data-e]').first.click();B.wait_for_selector('#sf');B.fill('#aa','50');B.click('#sf .btn');B.wait_for_selector('[data-da]');B.locator('dialog').evaluate("e=>{e.style.maxHeight='none'}");B.set_viewport_size({'width':390,'height':2600});B.screenshot(path='test/s12.png');B.locator('dialog').evaluate("e=>{e.style.maxHeight=''}");B.set_viewport_size({'width':390,'height':844})
    # the pay, worked out separately
    P=B.evaluate("(()=>{const e=S.emps[0],P=month(e,S);return{ded:P.ded,net:P.net,att:P.att,abs:P.abs,late:P.late,early:P.early,adv:P.adv,tr:P.trans}})()")
    import calendar;nd=calendar.monthrange(now.year,now.month)[1];rate=620/(nd*(en-st));L=X=A=0;n=now.day-1
    for i in range(1,n+1):
        if i%5==0:A+=1;continue
        if i%4==0:L+=33
        if i%6==0:X+=50
    ded=(A*(en-st)+L+X)*rate;ok('pay matches hand calculation',abs(P['ded']-ded)<.01 and abs(P['net']-(620+3*(n-A+1)-ded-50))<.01,(P,ded))
    B.click('[data-x]');B.click('nav [data-t=set]');B.fill('#km','owner@example.com');B.click('[data-k="0"]');B.click('#kf>.btn');B.wait_for_selector('#kd');B.screenshot(path='test/s15.png')
    with B.expect_download() as dl:B.click('#kd')
    dl.value.save_as('test/backup.xlsx');import openpyxl;wb=openpyxl.load_workbook('test/backup.xlsx');w=wb.worksheets[0];ok('excel opens, net matches',len(wb.worksheets)==4 and abs(w['O2'].value-P['net'])<.01 and sql('select mail from dw_orgs')=='owner@example.com',(wb.sheetnames,w['O2'].value));print([[c.value for c in r] for r in w.iter_rows()][:3])
    B.click('[data-x]');B.click('nav [data-t=month]');B.locator('main [data-e]').first.click()
    # fix a time by hand, month before, print
    B.locator('dialog .pc [data-d]').first.click();B.wait_for_selector('#xf');B.screenshot(path='test/s13.png');B.fill('#xi','08:00');B.click('#xf .btn');B.wait_for_timeout(700);ok('manager fixed time',sql(f"select m from dw_events where d='{m0}' and k='in' and how='mgr'")=='480')
    B.click('[data-x]');B.evaluate("window.print=()=>0");B.click('#pr');B.emulate_media(media='print');B.set_viewport_size({'width':794,'height':700});B.screenshot(path='test/s14.png');B.emulate_media(media='screen');B.set_viewport_size({'width':390,'height':844})
    B.click('[data-m] >> nth=0');B.wait_for_timeout(700);ok('previous month opens',B.evaluate('S.month')!=now.strftime('%Y-%m'))
    # reset throws the old phone out
    B.click('nav [data-t=team]');B.wait_for_timeout(600);B.locator('[data-f]').first.click();B.click('#rs');B.click('#rs');B.wait_for_timeout(700);E.reload();E.wait_for_selector('#lf');ok('old phone signed out',True)
    # other workplaces cannot touch this one; tables are closed
    c2=TM.evaluate("""async()=>{const id=await act('dw_org_put',{p:{name:'مؤسسة ثانية',owner:'رنا',phone:'71999888',plan:'y',price:'60',intro_n:'',intro_price:''}});await load();return org(id).code}""")
    r=B.evaluate("""async(c2)=>{const t=(await rpc('dw_code_use',{p_code:c2,p_pass:'secret2'})).token;const out=[];const id=S.emps[0].id;for(const [f,a] of [['dw_emp_act',{p_id:id,p_act:'stop'}],['dw_day_set',{p_emp:id,p_d:S.today,p_act:'paid'}],['dw_fix',{p_emp:id,p_d:S.today,p_in:1,p_out:2}],['dw_adv_add',{p_emp:id,p_d:S.today,p_a:1,p_note:''}],['dw_me',{p_month:null}]]){try{await rpc(f,{p_token:t,...a});out.push('LEAK '+f)}catch(e){out.push(e.message)}}out.push((await rpc('dw_boss',{p_token:t,p_month:null})).emps.length);return out}""",c2)
    ok('workplaces are separate',r==['denied']*5+[0],r)
    r=subprocess.run(['psql','-h','/tmp/dwpg','-p','5599','-U','postgres','-d','dw','-qAtc','set role anon; select * from dw_orgs'],capture_output=True,text=True);ok('tables closed','denied' in r.stderr)
    r=subprocess.run(['psql','-h','/tmp/dwpg','-p','5599','-U','postgres','-d','dw','-qAtc',"set role anon; select dw__daycode('a',now()::date)"],capture_output=True,text=True);ok('helpers closed','denied' in r.stderr)
    # money: agent collects, admin settles
    G.reload();G.wait_for_selector('.clock');G.click('nav [data-t=orgs]');G.locator('#v [data-o]').first.click();G.click('#pay');G.wait_for_selector('#yf');G.screenshot(path='test/t4.png');G.click('[data-k="3"]');ok('3 paid months = 12$',G.input_value('#m')=='12',G.input_value('#m'));G.click('#yf>.btn');G.wait_for_selector('dialog a');rec=up.unquote(G.get_attribute('dialog a','href'));ok('receipt text','$12' in rec and 'محل أبو علي' in rec,rec)
    G.click('#bb');G.wait_for_selector('.code');bl=G.evaluate("org(D0.orgs[0].id).bill");y,m_=now.year,now.month+3;ok('free month + 3 paid',bl['until']==('%d-%02d'%(y+(m_-1)//12,(m_-1)%12+1)) and bl['balance']==0,bl);G.click('[data-x]');G.click('nav [data-t=me]');ok('agent owes 6',G.evaluate('bal(D0.me)')==-6,G.evaluate('bal(D0.me)'));G.screenshot(path='test/t5.png',full_page=True)
    r=G.evaluate("""async()=>{const o=D0.orgs[0].id,out=[];for(const [f,a] of [['dw_org_act',{p_id:o,p_act:'stop'}],['dw_cfg_save',{p:{price:1}}],['dw_agent_put',{p:{name:'x',phone:'70999999',pass:'123456',commission:'99'}}],['dw_pay_del',{p_id:D0.pays[0].id}],['dw_move_add',{p_agent:D0.me,p_amount:5,p_dir:'from',p_note:''}]]){try{await act(f,a);out.push('LEAK '+f)}catch(e){out.push(e.message)}}return out}""");ok('agent cannot do admin things',r==['denied']*5,r)
    other=sql("select id from dw_orgs where name='مؤسسة ثانية'");r=G.evaluate("async(o)=>{const r=[];for(const [f,a] of [['dw_org_act',{p_id:o,p_act:'code'}],['dw_pay_add',{p_org:o,p_amount:5,p_period:'',p_note:'',p_by:'agent'}],['dw_org_put',{p:{id:o,name:'h',phone:'70111222'}}]])try{await act(f,a);r.push('LEAK')}catch(e){r.push(e.message)}return r}",other);ok('agent only his institutions',r==['denied']*3 and G.evaluate('D0.orgs.length')==1,r)
    r=B.evaluate("async()=>{try{await rpc('dw_team',{p_token:ME.t});return 'LEAK'}catch(e){return e.message}}");ok('manager is not team',r=='denied',r)
    TM.reload();TM.wait_for_selector('.stats');TM.screenshot(path='test/t6.png',full_page=True);TM.click('nav [data-t=team]');TM.screenshot(path='test/t7.png');TM.locator('#v [data-a]').first.click();TM.click('[data-mv=from]');ok('settle amount',TM.input_value('#m')=='6');TM.click('#mf>.btn');TM.wait_for_selector('dialog a');ok('settled',TM.evaluate('bal(D0.agents[0].id)')==0);TM.click('[data-x]')
    # late: warned, then locked, while employees go on
    sql("delete from dw_pays; update dw_orgs set joined_at=now()-interval '2 months' where owner='علي ناصر'")
    st_=json.loads(sql("select dw__bill(id) from dw_orgs where owner='علي ناصر'"));sql("update dw_cfg set lock_days=400");B.reload();B.wait_for_selector('text=اشتراكك متأخر');B.screenshot(path='test/t8.png');sql("update dw_cfg set lock_days=5");B.reload();B.wait_for_selector('text=الاشتراك موقوف');B.screenshot(path='test/t9.png')
    ok('locked manager gets nothing',B.evaluate("rpc('dw_boss',{p_token:ME.t,p_month:null}).then(r=>!r.emps&&r.locked)") and B.evaluate("act('dw_org_save',{p:{name:'z'}}).catch(e=>e.message)")=='locked')
    ec2=sql("select code from dw_emps where name like 'سامر%'");E.fill('#a',ec2);E.click('#lf .btn');E.fill('#p','1234');E.click('#jf .btn');E.wait_for_selector('#pu');ok('employee still works while locked',True)
    TM.click('nav [data-t=orgs]');TM.reload();TM.wait_for_selector('.stats');TM.click('nav [data-t=orgs]');TM.fill('#q','ابو علي');ok('search ignores hamza',TM.locator('#v [data-o]').count()==1);TM.screenshot(path='test/t10.png');TM.locator('#v [data-o]').first.click();TM.wait_for_selector('.code');TM.click('#pay');TM.wait_for_selector('#yf');TM.click('#yf>.btn');TM.wait_for_selector('dialog a');B.click('#rt');B.wait_for_selector('nav');ok('paying unlocks',True)
    TM.click('#bb');TM.click('#nc');TM.click('#nc');TM.wait_for_function("(c)=>document.querySelector('.code').textContent!==c",arg=mc);B.reload();B.wait_for_selector('#lf');ok('new code signs the manager out',True);ok('old code dead',B.evaluate("(c)=>rpc('dw_code',{p_code:c})",mc) is None)
    TM.click('[data-x]') if TM.locator('dialog[open]').count() else None
    # texts and settings
    TM.click('nav [data-t=text]');TM.screenshot(path='test/t11.png');TM.fill('#q','أنا موظف');TM.fill('#tl input','دخول الموظفين');TM.click('#sv');TM.wait_for_function("document.querySelector('#toast').textContent.includes('النصوص')")
    xc,X=ctx(33.8,35.5);X.goto(U);X.wait_for_selector('text=دخول الموظفين');X.locator('.hero img').click(click_count=5,delay=20);X.wait_for_url('**/team.html');ok('text changed for everyone; 5 taps open the team page',True)
    TM.click('nav [data-t=set]');TM.fill('#a1','7');TM.screenshot(path='test/t12.png',full_page=True);TM.click('#sf>.btn');TM.wait_for_function("document.querySelector('#toast').textContent.includes('الإعدادات')");ok('price saved',sql('select price from dw_cfg')=='7')
    TM.click('nav [data-t=orgs]');TM.fill('#q','ثانية');TM.locator('#v [data-o]').first.click();TM.click('#sp');TM.click('#sp');TM.wait_for_selector('#dl');TM.click('#dl');TM.click('#dl');TM.wait_for_function("D0.orgs.length===1");ok('stop then delete',True)
    TM.click('nav [data-t=team]');TM.locator('#v [data-a]').first.click();TM.click('#tg');TM.click('#tg');TM.wait_for_timeout(700);G.reload();G.wait_for_selector('#lf');ok('stopped agent is out',G.evaluate("rpc('dw_team_login',{p_id:'71222333',p_pass:'agent-pass'}).then(r=>r.err)")=='denied')
    # night shift
    eid=sql("select id from dw_emps where name like 'ريم%'");sql(f"update dw_terms set data=data||'{{\"start\":1320,\"end\":360}}' where emp_id='{eid}'")
    ok('night shift stays on its day',sql(f"select dw__place('{eid}','in','2026-11-10 00:10+02','Asia/Beirut')")=='(2026-11-09,1450)',sql(f"select dw__place('{eid}','in','2026-11-10 00:10+02','Asia/Beirut')"))
    ok('no page errors',not errs,errs);b.close()
