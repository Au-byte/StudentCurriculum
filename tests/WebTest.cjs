// Run only on a fresh disposable deployment with the sample SQL. No production URL override.
const {chromium}=require("playwright");
const assert=require("node:assert/strict");
const root="http://127.0.0.1:18080/StudentCurriculum/";
const original=process.env.SCS_DEMO_PASSWORD, next=process.env.SCS_TEST_PASSWORD;
if(!original||!next||process.env.SCS_TEST_DB?.match(/^scs_qa_[0-9_]+$/)==null)throw Error("Set test database and the two test passwords");
const cases=[["管理员","A001","AdmTeacher",15],["学生","202406060103","StuProfile",5],["教师","T0007","TeaProfile",4]];
const cardFormat=/^[0-9]{17}[0-9Xx]$/;
const cardsByStudent=new Map();
const demoStudent=cases[1][1];
const out=process.env.SCS_SCREEN_DIR;
(async()=>{
 const b=await chromium.launch({channel:"msedge",headless:true});
 const problems=[];
 try{
 for(const [role,id,previousHome,reports] of cases){
  const home="Workspace";
  const ctx=await b.newContext({viewport:{width:1430,height:920},locale:"zh-CN"});
  const page=await ctx.newPage();page.setDefaultTimeout(6500);
  page.on("pageerror",e=>problems.push([id,"script",e.message]));
  page.on("response",r=>{if(r.status()>=400)problems.push([id,r.url().replace(root,''),r.status()]);});
  await page.goto(root);
  if(out&&role==="管理员")await page.screenshot({path:out+"/login.png"});
  await page.selectOption("#login-id",role);
  await page.fill("#login-name",id);
  await page.fill("#login-password",process.env.SCS_CHANGED?next:original);
  await page.check("#remember");
  await page.click("#login-btn");
  if(!process.env.SCS_CHANGED){
   await page.fill("[name=oldPassword]",original);
   await page.fill("[name=newPassword]",next);
   await page.fill("[name=confirmPassword]",next);
   await page.click(".form-panel button[type=submit]");
  }
  await page.waitForURL(root+home);
  if(role!=="管理员"){
   for(const target of ["AdmStudent","AdmReport?preview=1&pick=students"]){
    const denial=await ctx.request.get(root+target);
    assert.equal(denial.status(),403);
    assert(!/[0-9]{17}[0-9Xx]/.test(await denial.text()),"no student identifiers on a forbidden page");
   }
  }
  const links=await page.locator("nav a").evaluateAll(as=>as.map(a=>a.getAttribute('href')));
  assert(links.includes(home)&&links.includes(previousHome),"new home and previous entry are accessible");
  assert.equal(links.length,{管理员:14,教师:11,学生:10}[role]);
  let count=0;
  for(const href of links){
   let res=await page.goto(root+href);
   assert.equal(res.status(),200,href);
   await page.waitForSelector("main h1");
   if((await page.locator('main .error').count())>0) problems.push([id,href,"error"]);
   if(out && href===home) await page.screenshot({path:out+'/'+role+'-workspace.png'});
   if(out && [previousHome,'AdmTerm','AdmSection','StuChoose','TeaCourse','AdmReport','AdmStudent'].includes(href))await page.screenshot({path:out+'/'+href+'.png'});
   if(href.endsWith("Report")){
    const keys=await page.locator('[name=pick]').evaluateAll(cs=>cs.map(c=>c.value));
    assert.equal(keys.length,reports);
    for(const key of keys){
     const r=await page.goto(root+href+"?report="+key);
     assert.equal(r.status(),200,href+" "+key);
     if(role==="教师" && key==="summary")assert.match(await page.locator("table").innerText(),/82\.71/);
     if(role==="管理员" && key==="students"){
      const ids=await page.locator('[data-col="身份证号"]').allTextContents();
      assert(ids.length===20 && ids.every(v=>cardFormat.test(v.trim())),"full identifiers on roster page");
     }
     if(role==="学生" && key==="profile"){
      const card=await page.locator('[data-col="身份证号"]').innerText();
      assert(cardFormat.test(card) && card===cardsByStudent.get(id),"student report matches roster");
     }
    }
    const r=await page.goto(root+href+"?preview=1&"+keys.map(k=>"pick="+k).join("&"));
    assert.equal(r.status(),200);
    assert.equal(await page.locator("section.report").count(),reports);
    const visibleCards=await page.locator('section.report [data-col="身份证号"]').allTextContents();
    if(role==="管理员"){
     const pairs=await page.locator('section.report tr:has([data-col="身份证号"])').evaluateAll(rows=>rows.map(row=>[
      row.querySelector('[data-col="学号"]').textContent.trim(),row.querySelector('[data-col="身份证号"]').textContent.trim()
     ]));
     assert.equal(pairs.length,24);
     for(const [number,value] of pairs){
      assert(cardFormat.test(value),"complete identifier in print preview");
      if(cardsByStudent.has(number))assert(cardsByStudent.get(number)===value,"management / preview mismatch");
      cardsByStudent.set(number,value);
     }
     assert.equal(new Set(cardsByStudent.values()).size,24);
    }else if(role==="学生"){
     assert(visibleCards.length===1 && visibleCards[0]===cardsByStudent.get(id),"only own ID in preview");
    }else{assert.equal(visibleCards.length,0);}
    if(out)await page.pdf({path:out+"/"+href+".pdf",preferCSSPageSize:true});
   }
   if(href==="AdmStudent"){
    const rows=await page.locator('tbody tr').evaluateAll(list=>list.map(row=>[
     row.querySelector('[data-col="姓名 / 学号"] small').textContent.trim(),
     row.querySelector('[data-col="身份证号"]').textContent.trim(),
     document.getElementById(row.querySelector('button[data-dialog]').dataset.dialog).querySelector('[name=card]').value
    ]));
    assert.equal(rows.length,20);
    for(const [number,value,field] of rows){
     assert(cardFormat.test(value) && value===field,"full ID in table and edit form");
     cardsByStudent.set(number,value);
    }
    const key=cardsByStudent.get(demoStudent);
    assert(key && cardFormat.test(key));
    await page.fill('.filters [name=q]',key);
    await page.click('.filters button[type=submit]');
    assert.equal(await page.locator('tbody tr').count(),1);
    assert((await page.locator('tbody tr').innerText()).includes(demoStudent),"identifier lookup");
   }
   if(href==="AdmTeacher"){
    const phones=await page.locator('[data-col="电话"]').allTextContents();
    assert(phones.length===10 && phones.every(v=>/^\d{11}$/.test(v.trim())),"teacher demo numbers");
   }
   if(href==="AdmCollegeMajor"){
    const phones=await page.locator('[data-col="联系电话"]').allTextContents();
    assert(phones.length===3 && phones.every(v=>/^\d{4}-\d{8}$/.test(v.trim())),"college demo numbers");
   }
   if(href==="TeaSingle"){
    const rows=await page.locator('tbody tr').evaluateAll(xs=>xs.map(x=>[...x.cells].map(c=>c.innerText)));
    const ranks=new Map();let ties=0;
    for(const r of rows){const group=r[3]+'|'+r[7];if(ranks.has(group)){assert.equal(ranks.get(group),r[0]);ties++;}else ranks.set(group,r[0]);}
    assert(ties>0,"same score shares the same rank within class");
   }
   if(href==="TeaIn"){
    await page.selectOption("select[name=section]","M0002T000720241");
    await page.locator(".filters button[type=submit]").click();
    await page.waitForSelector("table");
    assert.equal(await page.locator("tbody tr").count(),24);
   }
   if(href==="StuProfile"){
    assert.match(await page.locator(".metrics strong").first().innerText(),/^9$/);
    const card=await page.locator('.facts div').filter({hasText:"身份证号"}).locator("dd").innerText();
    assert(cardFormat.test(card) && card===cardsByStudent.get(id),"full ID on student profile");
   }
   count++;
  }
  await page.setViewportSize({width:390,height:844});await page.goto(root+home);
  if(out)await page.screenshot({path:out+"/"+role+"-narrow.png"});
  await page.locator('#toggle').click();await page.waitForTimeout(300);
  await page.locator('nav a').first().click();await page.waitForSelector('.identity');
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth),true);
  await page.locator("form[action=logout] button").click();await page.waitForSelector("#login-name");
  assert.equal(await page.inputValue('#login-name'),id);
  assert.equal(await page.inputValue('#login-id'),role);
  assert.equal(await page.inputValue('#login-password'),'');
  const stored=await page.evaluate(()=>Object.keys(localStorage));
  assert.deepEqual(stored.sort(),['scsId','scsRole']);
  console.log(role,"verified",count,"pages +",reports,"reports");
  await ctx.close();
 }
 console.log("errors:",problems);assert.deepEqual(problems,[]);
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
