// Exercise design-specific interactions against the isolated demo, immediately after WebTest.
const {chromium} = require('playwright');
const assert = require('node:assert/strict');
const root = 'http://127.0.0.1:18080/StudentCurriculum/';
const password = process.env.SCS_TEST_PASSWORD, out = process.env.SCS_SCREEN_DIR;
if (!password || !/^scs_qa_[0-9_]+$/.test(process.env.SCS_TEST_DB||'')) throw Error('Isolated demo required');
const sizes = [320,390,700,768,860,900,1024,1280,1440];
const roles = [['管理员','A001'],['学生','202406060103'],['教师','T0007']];
const issues = [];
let layouts = 0;
const jump = (p,path) => p.goto(root + path);
const view = (p,width) => p.setViewportSize({width,height:width===1280?720:width<=700?844:920});
const shot = async (p,name) => { if (out) await p.screenshot({path:out+'/'+name+'.png'}); };
async function measure(p, label) {
  const fit = await p.evaluate(() => {
    const root = document.documentElement;
    const elements = [...document.querySelectorAll('.login-content, main .page-head, main .metrics, main .board-card, main .toolbar, dialog[open]')];
    return [root.scrollWidth-root.clientWidth,...elements.map(e=>e.scrollWidth-e.clientWidth)];
  });
  if (fit.some(n=>n>1)) issues.push([label,p.viewportSize().width,'overflow',fit]);
  layouts++;
}
async function sign(browser, role, id) {
  const ctx = await browser.newContext({locale:'zh-CN',reducedMotion:'reduce',viewport:{width:1440,height:920}});
  const p = await ctx.newPage();
  p.setDefaultTimeout(6500);
  p.on('pageerror',e=>issues.push([role,'page',e.message]));
  p.on('console',m=>{if(m.type()==='error')issues.push([role,'console',m.text().slice(0,170)]);});
  p.on('response',r=>{if(r.status()>=400)issues.push([role,r.status(),r.url().replace(root,'')]);});
  const art=[];
  p.on('request', request=>{
    const file=new URL(request.url()).pathname.split('/').pop();
    if(file.startsWith('lake-'))art.push(file);
  });
  await jump(p,'');
  if (role==='管理员') {
    const checkCover=async(variant)=>{
      const measures=await p.evaluate(()=>{
        const card=document.querySelector('.login-content').getBoundingClientRect();
        const bg=getComputedStyle(document.body,'::before');
        return {picture:bg.backgroundImage,fit:bg.backgroundSize,center:Math.abs((card.right+card.left)/2-innerWidth/2),
          button:document.querySelector('#login-btn').getBoundingClientRect().bottom,view:innerHeight};
      });
      assert(measures.picture.includes(variant),variant+' at '+p.viewportSize().width);
      assert(measures.fit.includes('cover'));
      assert(measures.center<=1&&measures.button<=measures.view,'centered sign-in within viewport');
    };
    assert.deepEqual(art,['lake-morning.webp']);
    for(const width of sizes) {
      await view(p,width);
      await measure(p,'login');
      await checkCover(width<=p.viewportSize().height?'lake-morning-tall.webp':'lake-morning.webp');
      if([390,1280,1440].includes(width)) await shot(p,'signin-'+width);
    }
    await p.click('button[data-theme]');
    await checkCover('lake-evening.webp');
    art.length=0;
    await p.reload();
    await checkCover('lake-evening.webp');
    assert(art.every(file=>file==='lake-evening.webp'),'saved dark theme must not request the day background');
    await shot(p,'signin-dark');
    await view(p,390);
    await checkCover('lake-evening-tall.webp');
    await shot(p,'signin-dark-tall');
    await view(p,1440);
    await p.click('button[data-theme]');
    await p.fill('#login-password','visibility-test');
    await p.click('.reveal');
    assert.equal(await p.getAttribute('#login-password','type'),'text');
    await p.click('.reveal');
    assert.equal(await p.getAttribute('#login-password','type'),'password');
  }
  await p.click('[data-role="'+role+'"]');
  assert.equal(await p.inputValue('#login-id'),role);
  assert.equal(await p.inputValue('#login-password'),'');
  await p.fill('#login-name',id);
  await p.fill('#login-password',password);
  await p.click('#login-btn');
  await p.waitForURL(root+'Workspace');
  return p;
}
async function exercise(p,role) {
  const links=await p.locator('#sidebar nav a').evaluateAll(items=>items.map(a=>a.getAttribute('href')));
  assert.equal(await p.locator('.metrics strong').count(),4);
  const allowed = new Set(links);
  const targets = await p.locator('main a').evaluateAll(items=>items.map(a=>a.getAttribute('href').split('?')[0]));
  assert(targets.every(path=>allowed.has(path)),role+' workspace link outside menu');
  for(const href of links){
    await jump(p,href);
    assert.equal(await p.locator('main h1').count(),1,href);
    assert.equal(await p.locator('#sidebar a[aria-current]').getAttribute('href'),href);
    for(const width of sizes) {
      await view(p,width);
      await measure(p,role+'/'+href);
      if(width===390 && ['AdmSection','StuChoose','AdmStudent','TeaIn','AdmReport','TeaSingle'].includes(href)) await shot(p,href+'-narrow');
    }
    if(href==='Workspace'){
      await shot(p,role+'-home');
      await p.click('button[data-theme]');
      assert.equal(await p.getAttribute('html','data-theme'),'dark');
      await p.reload();
      assert.equal(await p.getAttribute('html','data-theme'),'dark');
      await shot(p,role+'-dark');
      await p.click('button[data-theme]');
    }
  }
  await p.click('#toggle');
  assert.equal(await p.getAttribute('#toggle','aria-expanded'),'false');
  await jump(p,'Workspace');
  assert(await p.locator('body.compact').count());
  await p.click('#toggle');
  await view(p,390);
  await p.click('#toggle');
  assert.equal(await p.getAttribute('#toggle','aria-expanded'),'true');
  await p.keyboard.press('Escape');
  assert.equal(await p.getAttribute('#toggle','aria-expanded'),'false');
  assert(await p.locator('#toggle:focus').count());
  await p.click('[data-find]');
  assert.equal(await p.locator('#finder .matches a').count(),links.length);
  await p.fill('#finder input','不存在的菜单');
  assert(await p.locator('#finder .hint').isVisible());
  await p.keyboard.press('Escape');
  await view(p,1440);
  await p.keyboard.press('Control+k');
  await p.fill('#finder input','统计报表');
  await p.keyboard.press('ArrowDown');
  await p.keyboard.press('Enter');
  await p.waitForURL(root+links.find(a=>a.endsWith('Report')));
  await p.click('[data-pick-all]');
  const picks=await p.locator('[name=pick]').count();
  assert.equal(await p.locator('[name=pick]:checked').count(),picks);
  await p.click('[data-pick-all]');
  assert(await p.locator('.report-options button[type=submit]').isDisabled());
  await p.locator('[name=pick]').first().check();
  await p.locator('[name=pick]').last().check();
  await p.click('.report-options button[type=submit]');
  assert.equal(await p.locator('section.report').count(),2);
  await p.emulateMedia({media:'print'});
  assert(!(await p.locator('.top').isVisible()));
  assert(!(await p.locator('.report-options').isVisible()));
  await p.emulateMedia({media:'screen'});
}
async function admin(p) {
  await jump(p,'AdmStudent');
  await p.locator('.switches a').getByText('在用',{exact:true}).click();
  await p.fill('.filters [name=q]','2024');
  await p.click('.filters [type=submit]');
  assert.equal(await p.locator('tbody tr').count(),20);
  await p.click('.pages [aria-label=下一页]');
  const search=new URL(p.url()).searchParams;
  assert.equal(search.get('state'),'在用');
  assert.equal(search.get('q'),'2024');
  assert.equal(await p.locator('tbody tr').count(),4);
  await p.locator('.switches a').getByText('已停用',{exact:true}).click();
  assert(await p.locator('.empty-state').isVisible());
  await p.click('.filters a');
  await view(p,390);
  await p.click('button[data-dialog].primary');
  await measure(p,'new student dialog');
  await shot(p,'dialog-narrow');
  await p.keyboard.press('Escape');
  await view(p,1440);
  await jump(p,'AdmSection');
  await p.locator('tbody [data-dialog]').first().click();
  assert.equal(await p.inputValue('dialog[open] [name=day]'),'1');
  await shot(p,'settings');
  await p.keyboard.press('Escape');
  await p.click('[data-find]');
  await p.fill('#finder input','管理');
  await shot(p,'find-menu');
  await p.keyboard.press('Escape');
}
async function student(p) {
  await jump(p,'StuChoose');
  await p.locator('.switches a').getByText('可选',{exact:true}).click();
  assert.equal(await p.locator('tbody tr').count(),6);
  await p.fill('.filters [name=q]','操作系统');
  await p.click('.filters [type=submit]');
  assert.equal(await p.locator('tbody tr').count(),3);
  await p.locator('tbody [data-dialog]').first().click();
  assert.match(await p.locator('dialog[open]').innerText(),/李强/);
  await p.keyboard.press('Escape');
  await p.locator('.switches a').getByText('时间冲突',{exact:true}).click();
  assert.equal(await p.inputValue('.filters [name=q]'),'操作系统');
  assert(await p.locator('.empty-state').isVisible());
  await p.click('.filters a');
  if(out) {
    await p.setViewportSize({width:1440,height:1060});
    await p.evaluate(()=>window.scrollTo(0,0));
    await p.locator('main').screenshot({path:out+'/selection-content.png'});
  }
  await p.click('button[data-theme]');
  assert.equal(await p.getAttribute('html','data-theme'),'dark');
  await shot(p,'select-dark');
  await view(p,390);
  assert.equal(await p.getAttribute('html','data-theme'),'dark');
  await shot(p,'select-dark-narrow');
}
async function teacher(p) {
  await jump(p,'Workspace');
  assert(await p.locator('.grade-books').count());
  await p.locator('.grade-books a').first().click();
  await p.waitForURL(root+'TeaIn?section=M0002T000720241');
  assert.equal(await p.locator('tbody tr').count(),24);
  await shot(p,'marks');
}
(async()=>{
  const b=await chromium.launch({channel:'msedge',headless:true});
  try{
    for(const [role,id] of roles){
      const p=await sign(b,role,id);
      await exercise(p,role);
      await ({管理员:admin,学生:student,教师:teacher})[role](p);
      console.log('UI',role,layouts,'responsive checks so far');
      await p.context().close();
    }
    assert.deepEqual(issues,[]);
    console.log('INTERFACE PASSED',layouts,'responsive checks + navigation, filters, dialogs, reports and themes');
  } finally {await b.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
