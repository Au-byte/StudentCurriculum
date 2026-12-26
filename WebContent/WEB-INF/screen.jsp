<%@ page language="java" contentType="text/html;charset=UTF-8" pageEncoding="UTF-8" import="studentCurriculum.Page,studentCurriculum.Account,static studentCurriculum.Page.e,static studentCurriculum.Page.icon" %>
<%
Page screen=(Page)request.getAttribute("page");
Account account=screen.actor;
String title=account==null?"登录":screen.title;
String brand="学生选课管理系统";
String logo="<img src='assets/mark.svg?v=5' width='34' height='34' alt=''>"+brand;
String theme="<button type='button' class='icon' data-theme aria-label='切换深浅主题' title='切换深浅主题'>"+icon("moon")+"</button>";
%>
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<meta name="csrf-token" content="<%=e(screen.token)%>">
<title><%=e(title)%> · <%=brand%></title>
<link rel="icon" type="image/svg+xml" href="assets/mark.svg?v=5">
<% if(account==null){ %><script src="assets/login-theme.js?v=6"></script><% } %>
<link rel="stylesheet" href="assets/portal.css?v=6">
<script src="assets/portal.js?v=5" defer></script>
</head>
<body class="<%=account==null?"login":"workspace"%>" data-page="<%=e(screen.path)%>">
<% if(account==null){ %>
<main class="login-box">
  <section class="login-content" aria-labelledby="portal-title">
    <header class="login-header">
      <%=theme%>
      <img class="login-mark" src="assets/mark.svg?v=5" alt="" width="52" height="52">
      <h1 id="portal-title"><%=brand%></h1>
      <p>请选择身份，使用对应账号登录</p>
    </header>
    <div class="login-form">
      <% if(!screen.problem.isEmpty()){ %><div class="alert error" role="alert"><%=icon("info")%><%=e(screen.problem)%></div><% } %>
      <form method="post" action="Login" id="login">
        <input type="hidden" name="csrf" value="<%=e(screen.token)%>">
        <label class="role-select">登录身份<select name="status" id="login-id"><option>学生</option><option>教师</option><option>管理员</option></select></label>
        <div class="roles" role="group" aria-label="登录身份" hidden>
          <button type="button" data-role="学生"><%=icon("cap")%>学生</button>
          <button type="button" data-role="教师"><%=icon("user")%>教师</button>
          <button type="button" data-role="管理员"><%=icon("shield")%>管理员</button>
        </div>
        <label for="login-name">账号</label>
        <div class="input-box"><%=icon("user")%><input id="login-name" type="text" name="num" placeholder="请输入账号" autocomplete="username" maxlength="12" required></div>
        <label for="login-password">密码</label>
        <div class="input-box"><%=icon("lock")%><input id="login-password" type="password" name="password" placeholder="请输入密码" autocomplete="current-password" maxlength="128" required></div>
        <label class="check"><input type="checkbox" id="remember">记住账号和身份</label>
        <button class="primary" id="login-btn" type="submit">登录系统<%=icon("arrow")%></button>
      </form>
      <p class="login-note"><%=icon("shield")%>首次登录需改密，公共设备请勿记住账号。</p>
    </div>
  </section>
</main>
<% }else{
String[][] admin={
  {"教务管理","AdmTeacher","教师管理","users","TEACHER_MANAGE"},{"教务管理","AdmStudent","学生管理","cap","STUDENT_MANAGE"},
  {"教务管理","AdmCollegeMajor","学院与专业","college","ORG_MANAGE"},{"教务管理","AdmCourse","课程管理","book","COURSE_MANAGE"},
  {"教务管理","AdmTerm","学期管理","calendar","TERM_MANAGE"},{"教务管理","AdmSection","教学班管理","grid","TERM_MANAGE"},
  {"学业管理","AdmRewardPunishment","奖惩管理","award","REWARD_MANAGE"},{"学业管理","AdmMakeupRetake","补考重修","repeat","MAKEUP_RETAKE"},
  {"学业管理","AdmReport","统计报表","chart","REPORT_VIEW"},{"系统管理","AdmAudit","操作记录","history","AUDIT_VIEW"},
  {"系统管理","AdmAdmin","管理员账号","shield","ACCOUNT_MANAGE"}};
String[][] teacher={
  {"教学管理","TeaCourse","任课课程","book","TEACH"},{"教学管理","TeaSetup","开课管理","add","TEACH"},
  {"教学管理","TeaIn","成绩录入","edit","GRADE_INPUT"},{"成绩分析","TeaGpa","班级均绩排名","rank","TEACH"},
  {"成绩分析","TeaSingle","单科成绩排名","list","TEACH"},{"成绩分析","TeaAve","课程平均分","average","TEACH"},
  {"成绩分析","TeaReport","统计报表","chart","REPORT_VIEW"},{"个人中心","TeaProfile","个人信息","user","SELF"}};
String[][] student={
  {"选课管理","StuChoose","选课","add","COURSE_SELECT"},{"选课管理","StuCourse","我的课程","book","COURSE_SELECT"},
  {"学业记录","StuGrade","成绩查询","check","SELF"},{"学业记录","StuRewardPunishment","奖惩记录","award","SELF"},
  {"学业记录","StuMakeupRetake","补考重修","repeat","SELF"},{"学业记录","StuReport","统计报表","chart","REPORT_VIEW"},
  {"个人中心","StuProfile","个人信息","user","SELF"}};
String[][] links=account.role.equals("ADMIN")?admin:account.role.equals("TEACHER")?teacher:student;
boolean home=screen.path.equals("Workspace")&&screen.problem.isEmpty();
%>
<a href="#main" class="skip">跳到主要内容</a>
<header class="top">
  <a class="brand" href="<%=account.home()%>"><%=logo%></a>
  <button type="button" class="icon" id="toggle" aria-controls="sidebar" aria-label="切换导航菜单" aria-expanded="true"><%=icon("collapse")%></button>
  <div class="crumbs">
    <% if(!home&&!account.mustChange){ %><a href="<%=account.home()%>">工作台</a><%=icon("right")%><% } %>
    <span><%=e(screen.title)%></span>
  </div>
  <span class="spacer"></span>
  <span class="term"><%=icon("calendar")%><%=e(screen.termText)%></span>
  <% if(!account.mustChange){ %><button type="button" class="icon" data-find aria-label="搜索菜单" aria-keyshortcuts="Control+k Meta+k" title="搜索菜单 (Ctrl + K)"><%=icon("search")%></button><% } %>
  <%=theme%>
  <div class="identity">
    <span class="avatar" aria-hidden="true"><%=Page.initial(account.name)%></span>
    <div><strong><%=e(account.name)%></strong><small><%=account.title()%><%=account.role.equals("ADMIN")?"":" · "+e(account.id)%></small></div>
  </div>
  <form method="post" action="logout"><input type="hidden" name="csrf" value="<%=e(screen.token)%>"><button class="icon" type="submit" aria-label="退出登录" title="退出登录"><%=icon("exit")%></button></form>
</header>
<button class="scrim" tabindex="-1" type="button" aria-label="收起菜单"></button>
<aside id="sidebar">
  <nav aria-label="主菜单">
    <% String group="";
       if(!account.mustChange){ %>
      <a href="Workspace" <%=home?"aria-current='page'":""%> title="工作台"><%=icon("workspace")%><span>工作台</span></a>
      <% for(String[] item:links){if(!account.has(item[4]))continue;
         if(!group.equals(item[0])){group=item[0]; %><h2><%=group%></h2><% } %>
        <a href="<%=item[1]%>" <%=item[1].equals(screen.path)?"aria-current='page'":""%> title="<%=item[2]%>"><%=icon(item[3])%><span><%=item[2]%></span></a>
      <% } if(!group.equals("个人中心")&&!group.equals("系统管理")){ %><h2>系统</h2><% } %>
      <a href="SystemIntro" <%="SystemIntro".equals(screen.path)?"aria-current='page'":""%> title="系统说明"><%=icon("info")%><span>系统说明</span></a>
    <% } %>
    <a href="<%=account.passwordPath()%>" <%=account.passwordPath().equals(screen.path)?"aria-current='page'":""%> title="修改密码"><%=icon("lock")%><span>修改密码</span></a>
  </nav>
  <div class="side-term"><%=icon("calendar")%><%=e(screen.termText)%></div>
</aside>
<main id="main" class="content" tabindex="-1">
  <% if(!home){ %>
    <div class="page-head">
      <div><h1><%=e(screen.title)%></h1><% if(!screen.intro.isEmpty()){ %><p class="intro"><%=e(screen.intro)%></p><% } %></div>
      <%=screen.pageAction%>
    </div>
  <% } %>
  <% if(!screen.notice.isEmpty()){ %><div class="alert" role="status"><%=icon("success")%><span><%=e(screen.notice)%></span><button type="button" class="icon" data-dismiss aria-label="关闭提示"><%=icon("close")%></button></div><% } %>
  <% if(!screen.problem.isEmpty()){ %><div class="alert error" role="alert"><%=icon("info")%><%=e(screen.problem)%></div><% } %>
  <%=screen.html()%>
</main>
<% if(!account.mustChange){ %>
<dialog id="finder" aria-labelledby="find-label">
  <header><h2 id="find-label">搜索菜单</h2><button type="button" data-close aria-label="关闭"><%=icon("close")%></button></header>
  <div class="find-form"><input type="search" placeholder="输入功能名称" aria-label="搜索菜单" autofocus></div>
  <div class="matches"></div><p class="hint" role="status" hidden>没有找到匹配的功能。</p>
</dialog>
<% } } %>
</body>
</html>
