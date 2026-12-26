// Runs after WebTest in an isolated server. Restore every changed time and drop all test selections.
const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const root = 'http://127.0.0.1:18080/StudentCurriculum/';
const password = process.env.SCS_TEST_PASSWORD;
if (!password || !/^scs_qa_[0-9_]+$/.test(process.env.SCS_TEST_DB || '')) throw Error('Use scripts/test-local.ps1 on a disposable database');
const times = {
  'J0003T000220241': '周一 第1–3节',
  'J0003T000320241': '周一 第5–7节',
  'J0004T000320241': '周三 第3–4节',
  'J0004T000420241': '周三 第5–6节',
  'M0002T000720241': '周五 第1–4节',
  'J0001T000120240': '周二 第1–4节',
  'J0001T000520240': '周二 第5–8节',
  'J0005T000420240': '周四 第1–3节',
  'J0006T000120250': '周一 第1–3节',
  'J0008T000720250': '周二 第5–7节',
  'J0007T000120250': '周三 第1–3节',
  'J0006T000820250': '周三 第5–7节',
  'L0002T000820250': '周四 第3–4节',
  'J0006T001020250': '周五 第1–3节'
};
const li='J0006T000120250', yu='J0006T000820250', zhang='J0006T001020250';
const compiler='J0007T000120250', software='J0008T000720250', info='L0002T000820250';
const button=(parent,name)=>parent.getByRole('button',{name,exact:true});
const adminRow=(p,key)=>p.locator('tbody tr').filter({hasText:key});
const menu=(p,page)=>p.goto(root+page);
const mine=(p,key)=>p.locator('tbody tr').filter({has:p.locator('input[name=section][value="'+key+'"]')});
const softRow=p=>p.locator('tbody tr').filter({hasText:'J0008'});
let checks=0;
function ok(name){console.log('TIMETABLE',++checks,name);}
async function login(b,role,id) {
  const context=await b.newContext({locale:'zh-CN',viewport:{width:1600,height:950}});
  const page=await context.newPage();
  page.setDefaultTimeout(7000);
  page.on('dialog',d=>d.accept());
  await menu(page,'');
  await page.selectOption('#login-id',role);
  await page.fill('#login-name',id);
  await page.fill('#login-password',password);
  await page.click('#login-btn');
  await page.waitForSelector('.identity');
  return page;
}
async function submit(page,scope,label,route) {
  const response=page.waitForResponse(r=>r.url()===root+route&&r.request().method()==='POST');
  await button(scope,label).click();
  const status=(await response).status();
  await page.waitForLoadState('domcontentloaded');
  return status;
}
async function changeTime(admin,key,day,start,end,reason) {
  await menu(admin,'AdmSection');
  await button(adminRow(admin,key),'排课与容量').click();
  const d=admin.locator('dialog[open]');
  await d.locator('[name=day]').selectOption(String(day));
  await d.locator('[name=first]').fill(String(start));
  await d.locator('[name=last]').fill(String(end));
  const status=await submit(admin,d,'保存','AdmSection');
  assert.equal(status,reason?422:303);
  assert((await admin.locator('main').innerText()).includes(reason||'教学班已更新'));
}
async function choose(p,key) {
  await menu(p,'StuChoose');
  const status=await submit(p,mine(p,key),'选课','StuChoose');
  assert.equal(status,303,key+' expected to be available');
  assert.match(await p.locator('main').innerText(),/选课成功/);
}
async function drop(p,key) {
  await menu(p,'StuCourse');
  assert.equal(await submit(p,mine(p,key),'退课','StuCourse'),303);
  assert.match(await p.locator('main').innerText(),/名额已释放/);
}
async function roster(p,expected) {
  await menu(p,'StuCourse');
  const keys=await p.locator('tbody input[name=section]').evaluateAll(xs=>xs.map(x=>x.value));
  assert.deepEqual(keys.sort(),[...expected].sort(),'current term enrollment set');
}
async function timetable(admin) {
  await menu(admin,'AdmSection');
  assert.equal(await admin.locator('tbody tr').count(),14);
  for (const [id,label] of Object.entries(times)) {
    const r=adminRow(admin,id);
    assert.equal(await r.locator('[data-col=上课时间]').innerText(),label,id);
    if(id.endsWith('20250')) assert.equal(await r.locator('[data-col=人数]').innerText(),'0',id);
  }
}
(async()=>{
  const browser=await chromium.launch({channel:'msedge',headless:true});
  try {
    const admin=await login(browser,'管理员','A001');
    const stu=await login(browser,'学生','202406060103');
    await timetable(admin);
    await menu(stu,'StuChoose');
    assert.equal(await button(stu,'选课').count(),6);
    ok('14 weekly times and 6 current options');
    await menu(stu,'StuCourse');
    assert.match(await stu.locator('tbody tr').filter({hasText:'J0003'}).innerText(),/周一 第1–3节/);
    await changeTime(admin,compiler,1,3,4,'该教师同一时段已有其他课程');
    await timetable(admin);
    ok('teacher overlap rejected; time unchanged');
    for(const key of [li,yu,zhang]){
      await choose(stu,key);
      assert.equal(await stu.locator('tbody tr').filter({hasText:'J0006'}).count(),0);
      for(const other of [compiler,software,info]) await choose(stu,other);
      await roster(stu,[key,compiler,software,info]);
      if(key===li) {
        ok('same time in a past term is allowed');
        await changeTime(admin,software,1,2,4,'新时段与已选学生的课表冲突');
        await menu(admin,'AdmSection');
        assert.equal(await adminRow(admin,software).locator('[data-col=上课时间]').innerText(),times[software]);
        ok('rescheduling against an enrolled student is rejected');
      }
      for(const k of [key,compiler,software,info]) await drop(stu,k);
      ok('all four subjects selectable with '+key);
    }
    await choose(stu,yu); // Wednesday 5-7
    await menu(stu,'Workspace');
    assert.equal(await stu.locator('.agenda li').count(),1);
    assert.match(await stu.locator('.agenda li').innerText(),/操作系统原理/);
    assert.match(await stu.locator('.agenda li').innerText(),/第5–7节/);
    assert.equal(await stu.locator('.metrics strong').nth(1).innerText(),'3');
    const second=await stu.context().newPage();
    second.setDefaultTimeout(7000);
    second.on('dialog',d=>d.accept());
    for(const [start,end,label] of [[5,7,'equal'],[3,5,'left endpoint'],[7,8,'right endpoint'],[6,6,'inside'],[4,8,'enclosing']]){
      await menu(stu,'StuChoose');
      assert.equal(await button(softRow(stu),'选课').count(),1);
      await changeTime(admin,software,3,start,end);
      await menu(second,'StuChoose');
      assert.match(await softRow(second).innerText(),/时间冲突/);
      assert.equal(await button(softRow(second),'选课').count(),0);
      assert.equal(await submit(stu,softRow(stu),'选课','StuChoose'),422);
      assert.match(await stu.locator('main').innerText(),/上课时间冲突/);
      if(start===7 && process.env.SCS_SCREEN_DIR) await stu.locator('.alert.error').screenshot({path:process.env.SCS_SCREEN_DIR+'/server-block.png'});
      await roster(stu,[yu]);
      await menu(second,'StuChoose');
      assert.equal(await softRow(second).locator('[data-col=余量]').innerText(),'50');
      assert.match(await softRow(second).innerText(),/与《操作系统原理》冲突/);
      if(start===7) {
        if(process.env.SCS_SCREEN_DIR) {
          await second.locator('.table-wrap').screenshot({path:process.env.SCS_SCREEN_DIR+'/conflict.png'});
          await second.locator('main').screenshot({path:process.env.SCS_SCREEN_DIR+'/selection-conflict.png'});
        }
        await second.locator('.switches a').getByText('时间冲突',{exact:true}).click();
        assert.equal(await second.locator('tbody tr').count(),1);
        assert.equal(await softRow(second).count(),1);
        await second.locator('.switches a').getByText('可选',{exact:true}).click();
        assert.equal(await softRow(second).count(),0);
        assert.equal(await button(second,'选课').count(),2);
      }
      await changeTime(admin,software,2,5,7);
      ok('UI and stale submission rejected; no seat consumed: '+label);
    }
    for(const [day,first,last] of [[3,3,4],[3,8,9],[2,5,7]]){
      await changeTime(admin,software,day,first,last);
      await choose(stu,software);
      await roster(stu,[yu,software]);
      await drop(stu,software);
      ok('allowed: '+day+' / '+first+'-'+last);
    }
    await changeTime(admin,software,3,7,8);
    await drop(stu,yu);
    await choose(stu,software);
    await menu(stu,'StuChoose');
    const os=stu.locator('tbody tr').filter({hasText:'J0006'});
    assert.equal(await os.count(),3);
    assert.equal(await button(os,'选课').count(),2);
    assert.match(await os.filter({hasText:'余海潮'}).innerText(),/时间冲突/);
    await drop(stu,software);
    ok('drop releases slot; two alternative sections remain available');
    await Promise.all([menu(stu,'StuChoose'),menu(second,'StuChoose')]);
    const responses=await Promise.all([submit(stu,mine(stu,yu),'选课','StuChoose'),submit(second,mine(second,software),'选课','StuChoose')]);
    assert.deepEqual([...responses].sort(),[303,422]);
    const winner=responses[0]===303?yu:software;
    await roster(stu,[winner]);
    await drop(stu,winner);
    ok('two simultaneous overlapping requests leave exactly one selection');
    await changeTime(admin,software,2,5,7);
    await roster(stu,[]);
    await timetable(admin);
    ok('original schedule and seats restored');
    console.log('TIMETABLE PASSED',checks);
  } finally {await browser.close();}
})().catch(err=>{console.error(err);process.exitCode=1;});
