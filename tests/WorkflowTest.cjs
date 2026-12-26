// Uses the isolated instance AFTER WebTest. All fixtures are disposable.
const {chromium}=require("playwright");
const assert=require("node:assert/strict");
const root="http://127.0.0.1:18080/StudentCurriculum/";
const testPass=process.env.SCS_TEST_PASSWORD;
if(!testPass || !/^scs_qa_[0-9_]+$/.test(process.env.SCS_TEST_DB||""))throw Error("Isolated database required");
const replacement="Changed-"+testPass;
const unique=String(process.env.SCS_CASE||'13').padStart(2,'0');
const college='D'+unique,major='P'+unique,student='2099000000'+unique,teacher='T98'+unique,course='C98'+unique,termYear='21'+unique;
const byText=(p,t)=>p.locator('tbody tr').filter({hasText:t}).first();
const named=(p,t)=>p.getByRole("button",{name:t,exact:true}).first();
let pass=0;
function ok(label){console.log(++pass,label)}
async function expectPage(p,text){
 await p.waitForLoadState("domcontentloaded");
 const body=await p.locator("main").innerText();
 assert(body.includes(text),p.url()+" expected "+text+" got "+body.slice(0,210));
 ok(text);
}
async function fill(scope,fields){
 for(const [k,v] of Object.entries(fields)){
  const item=scope.locator('[name="'+k+'"]');
  const tag=await item.evaluate(e=>e.tagName);
  if(tag==='SELECT') await item.selectOption(String(v)); else await item.fill(String(v));
 }
}
async function popup(page,parent,label,fields,expect){
 await named(parent,label).click();
 const box=page.locator("dialog[open]");await box.waitFor();
 await fill(box,fields);
 await named(box,"保存").click();
 await expectPage(page,expect);
}
async function click(p,scope,l,msg){
 await named(scope,l).click();await expectPage(p,msg);
}
const jump=(p,path)=>p.goto(root+path);
async function sign(browser,role,id,oldPass,change=false){
 const context=await browser.newContext({viewport:{width:1500,height:900},locale:'zh-CN'});
 const p=await context.newPage();p.setDefaultTimeout(5500);p.on('dialog',d=>d.accept());
 p.on('pageerror',e=>{throw e;});
 await jump(p,'');
 await p.locator('button[data-theme]').click();
 assert.equal(await p.locator('html').getAttribute('data-theme'),'dark');
 await p.locator('button[data-theme]').click();
 await fill(p,{status:role,num:id,password:oldPass});
 await p.locator("#login-btn").click();
 if(change){
  await expectPage(p,'首次登录');
  await fill(p,{oldPassword:oldPass,newPassword:replacement,confirmPassword:replacement});
  await named(p,'保存新密码').click();await expectPage(p,'密码已更新');
 }
 assert.equal(await p.locator('.identity').count(),1);
 return p;
}
(async()=>{
 const browser=await chromium.launch({channel:'msedge',headless:true});
 try {
 const admin=await sign(browser,'管理员','A001',testPass);
 const studentPage=await sign(browser,'学生','202406060103',testPass);
 const pendingTeacher=await sign(browser,'教师','T0004',process.env.SCS_DEMO_PASSWORD,true);
 await jump(pendingTeacher,'TeaSingle?section=J0005T000420240');
 const pending=await pendingTeacher.locator('[data-col=排名]').allInnerTexts();
 assert.equal(pending.length,12);assert(pending.every(v=>v==='—'));ok('pending grades have no rank');
 await jump(admin,'AdmMakeupRetake');
 const markRow=byText(admin,"202406060103");
 await popup(admin,markRow,"编辑",{grade:"75"},"最终成绩、学分和均绩已同步");
 await jump(studentPage,'StuProfile');
 assert.equal(await studentPage.locator('.metrics strong').first().innerText(),"13");ok("resit updates credits");
 await popup(admin,markRow,"编辑",{grade:"54"},"最终成绩、学分和均绩已同步");
 await jump(studentPage,'StuProfile');assert.equal(await studentPage.locator('.metrics strong').first().innerText(),"9");ok("failed resit recalculates credits");
 await jump(admin,"AdmCollegeMajor");
 await popup(admin,admin,"新增学院",{id:college,name:'测试学院'+unique,phone:'1211',address:'教学楼'},"学院信息已保存");
 await popup(admin,admin,"新增专业",{id:major,name:'测试专业',direction:'综合',college},"专业信息已保存");
 await click(admin,byText(admin,major),'停用','历史记录已保留');
 await click(admin,byText(admin,major),'恢复','已恢复使用');
 await popup(admin,admin,"新增班级",{id:'B'+unique,name:'测试班'+unique,major},"班级信息已保存");
 await jump(admin,'AdmTeacher');
 await popup(admin,admin,'新增教师',{id:teacher,name:"测试教师",sex:'女',age:'36',rank:'讲师',phone:'分机 1201',college,newPassword:testPass,confirmPassword:testPass},'教师信息已保存');
 await popup(admin,byText(admin,teacher),'编辑',{age:'37'},'教师信息已保存');
 await jump(admin,'AdmStudent');
 const demoCard='9'.repeat(15)+unique+'X',updatedCard='8'.repeat(15)+unique+'X';
 const otherCard=await admin.locator('tbody [data-col=身份证号]').first().innerText();
 const findStudent=async()=>{
  await jump(admin,'AdmStudent');
  await fill(admin,{q:student});await named(admin,'查询').click();
  return byText(admin,student);
 };
 await popup(admin,admin,'新增学生',{id:student,name:'测试学生',sex:'男',age:'19',class:'B'+unique,place:'杭州',card:demoCard,newPassword:testPass,confirmPassword:testPass},'学生信息已保存');
 let current=await findStudent();
 assert((await current.locator('[data-col=身份证号]').innerText())===demoCard,'full ID on new student');
 await popup(admin,current,'编辑',{age:'20'},'学生信息已保存');
 current=await findStudent();
 assert((await current.locator('[data-col=身份证号]').innerText())===demoCard,'editing another field preserves ID');
 await popup(admin,current,'编辑',{card:otherCard},'该身份证号已由其他学生使用');
 current=await findStudent();
 assert((await current.locator('[data-col=身份证号]').innerText())===demoCard,'duplicate leaves original value');
 await popup(admin,current,'编辑',{card:''},'学生信息已保存');
 current=await findStudent();
 assert.equal(await current.locator('[data-col=身份证号]').innerText(),'—');
 await popup(admin,current,'编辑',{card:updatedCard.toLowerCase()},'学生信息已保存');
 current=await findStudent();
 assert((await current.locator('[data-col=身份证号]').innerText())===updatedCard,'ID can be restored with X');
 ok('identity fields, duplicate handling, clear and update');
 await jump(admin,'AdmRewardPunishment');
 await popup(admin,admin,'新增奖惩',{student,type:'奖励',name:'测试奖项'+unique},'奖惩信息已保存');
 await popup(admin,byText(admin,student),'作废',{reason:'测试结束'},'已作废');
 await popup(admin,admin,'新增奖惩',{student,type:'奖励',name:'测试奖项'+unique},'奖惩信息已保存');
 await jump(admin,'AdmCourse');
 await popup(admin,admin,'新增课程',{id:course,name:'测试课程'+unique,college,hours:'32',credit:'3.5'},'课程信息已保存');
 const t=await sign(browser,'教师',teacher,testPass,true);
 const s=await sign(browser,'学生',student,testPass,true);
 await jump(s,'StuProfile');
 assert((await s.locator('.facts').innerText()).includes(updatedCard),'updated ID visible on own profile');
 await jump(t,"TeaSetup");
 await popup(t,byText(t,course),'开课',{capacity:'1',day:'2',first:'2',last:'3'},'教学班已开设');
 await jump(t,'TeaCourse');await click(t,byText(t,course),'取消开课','记录已保留');
 await jump(t,"TeaSetup");await popup(t,byText(t,course),'开课',{capacity:'1',day:'2',first:'2',last:'3'},'教学班已开设');
 await jump(admin,'AdmSection');
 await popup(admin,byText(admin,'J0006T000120250'),'排课与容量',{day:'2',first:'3',last:'4'},'教学班已更新');
 await jump(s,'StuChoose');await click(s,byText(s,course),'选课','选课成功');
 assert.match(await s.locator('tbody tr').filter({hasText:'J0006'}).first().innerText(),/时间冲突/);ok('blocked row for overlapping course');
 await jump(studentPage,'StuChoose');assert.match(await byText(studentPage,course).innerText(),/已满/);ok("full seat unavailable");
 await jump(s,'StuCourse');await click(s,byText(s,course),'退课','名额已释放');
 await jump(s,'StuChoose');await click(s,byText(s,course),'选课','选课成功');
 await jump(t,'TeaIn');
 const key=await t.locator('select[name=section] option').last().getAttribute("value");
 await t.selectOption('select[name=section]',key);await named(t,"查询").click();
 await t.locator('[data-next-mark]').click();
 assert.equal(await t.locator(':focus').getAttribute('name'),'mark_'+student);
 await fill(t,{["mark_"+student]:"100.0"});
 assert.match(await t.locator('[data-progress]').innerText(),/已填 1 \/ 1 人.*1 处未保存/);
 assert.equal(await t.locator('[data-next-mark]').isVisible(),false);
 await named(t,"保存成绩").click();await expectPage(t,"已保存 1 条成绩");
 await jump(s,'StuProfile');assert.equal(await s.locator(".metrics strong").first().innerText(),"3.5");ok("100.0 persisted and credited");
 await jump(s,'StuCourse');await expectPage(s,'不可退');
 await jump(t,'TeaSingle');await expectPage(t,'100');
 await jump(t,'TeaAve');await expectPage(t,'100');
 await jump(admin,'AdmTerm');await popup(admin,admin,'新增学期',{year:termYear,term:'上学期',starts:termYear+'-01-01T08:00',ends:termYear+'-01-04T08:00',drop:termYear+'-01-06T08:00',grades:termYear+'-05-08T08:00'},'学期信息已保存');
 await click(admin,byText(admin,termYear),"设为当前","当前学期已切换");
 await jump(s,'StuChoose');await expectPage(s,'当前不在选课时间内');
 await click(admin,byText(admin,'2025'),"设为当前","当前学期已切换");
 await jump(admin,'AdmStudent');await fill(admin,{q:student});await named(admin,"查询").click();
 await click(admin,byText(admin,student),"停用","历史记录已保留");
 await jump(s,"StuProfile");await expectPage(s,"登录已失效");
 await jump(t,"TeaIn?section="+key);assert.equal(await t.locator("input[name=mark_"+student+"]").inputValue(),"100");ok("history retained after deactivation");
 await jump(admin,'AdmAudit');await expectPage(admin,'录入成绩');
 console.log("WORKFLOW PASSED",pass);
 }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1});
