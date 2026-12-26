# 环境配置与部署

## 本地启动

在 Windows 10 / 11 x64 上使用项目根目录的 `Start.cmd`、`Check.cmd` 和 `Stop.cmd`。它们调用系统的 64 位 Windows PowerShell 5.1。项目没有安装 Windows 服务，也无需修改系统的 Java、PATH 或 MySQL 设置。

| 操作 | PowerShell 命令 |
| --- | --- |
| 检查项目与实例 | `.\Check.cmd` |
| 正常启动 | `.\Start.cmd` |
| 不自动打开浏览器 | `.\Start.cmd -NoBrowser` |
| 仅使用本地组件 | `.\Start.cmd -Offline` |
| 停止并保留数据 | `.\Stop.cmd` |

在终端自动化测试时，将 `-Quiet` 放在第一个参数位置，命令将跳过按键等待。静默启动和输出重定向时不会打印密码或打开浏览器。普通启动窗口会显示本实例的初始密码，仅对还未改密的账号有效。不要将该窗口的截图发到公开仓库。

### 本地配置

默认配置见 [defaults.json](../config/defaults.json)。如需调整，先停止当前实例，在项目根目录执行以下命令。已有本地配置时直接编辑即可。

```powershell
if (!(Test-Path .\config\local.json)) {
    Copy-Item .\config\defaults.json .\config\local.json
}
```

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `instance` | `course` | 小写字母开头，最多 24 个小写字母、数字、下划线或连字符 |
| `webPort` | 18088 | 网页首选端口 |
| `mysqlPort` | 13306 | 独立 MySQL 首选端口 |
| `shutdownPort` | 18005 | Tomcat 本机关停端口 |
| `openBrowser` | `true` | 启动成功时打开浏览器 |

端口范围为 1024 至 65535，三者必须不同。三个服务端口都只监听 `127.0.0.1`。端口忙时自动寻找空闲端口，访问地址以启动窗口为准。脚本只停止属于该实例的进程。

相同 Windows 用户下，同名实例共用数据，即使源码目录不同。需要全新演示时，将 `instance` 改成未用过的名称，例如 `course2`。记得先停止旧实例。恢复原来的名称即可继续使用原库。不要把修改过的 `local.json` 提交到仓库。

### 组件和离线运行

首次运行通过 Windows 自带的 `curl.exe` 下载以下五个原始文件。文件名、版本、下载地址与 SHA-256 均列在 [dependencies.json](../config/dependencies.json)。默认缓存目录为 `%LOCALAPPDATA%\StudentCurriculum\cache`。

| 组件 | 用途 | 官方来源 |
| --- | --- | --- |
| Temurin 21.0.13.1+2 JRE | 运行 Java 应用 | [Adoptium](https://github.com/adoptium/temurin21-binaries/releases/tag/jdk-21.0.13.1%2B2) |
| Tomcat 9.0.125 | Servlet、JSP 及 Eclipse JDT 编译器 | [Apache Tomcat](https://archive.apache.org/dist/tomcat/tomcat-9/v9.0.125/bin/) |
| MySQL Community 8.0.46 | 独立数据库服务和客户端 | [MySQL](https://dev.mysql.com/downloads/mysql/8.0.html) |
| Connector/J 8.0.33 | JDBC 驱动 | [Maven Central](https://repo.maven.apache.org/maven2/com/mysql/mysql-connector-j/8.0.33/) |
| Bouncy Castle 1.87 | Argon2id 密码处理 | [Maven Central](https://repo.maven.apache.org/maven2/org/bouncycastle/bcprov-jdk18on/1.87/) |

需要离线初始化时，把清单列出的三个 ZIP 和两个 JAR 原样放入缓存目录，保持文件名不变，无需解压。也可在当前 PowerShell 窗口设置 `$env:SCS_CACHE_DIR` 为另一个本地绝对路径。用 `.\Check.cmd -Offline` 检查后运行 `.\Start.cmd -Offline`。只复制清单列出的五个文件即可。实例创建成功后重启会使用已安装的运行环境，不依赖下载缓存。

旧开发目录中若已有匹配版本的 JAR，脚本会先校验其内容。全新源码会自动取得依赖，JAR 无需纳入版本管理。第三方组件的许可文本随其原始发行文件提供。

### 本地数据与更新

- 默认实例目录为 `%LOCALAPPDATA%\StudentCurriculum\instances\course`。遇到 MySQL 不支持的中文或特殊用户路径时，脚本会使用 `%ProgramData%\StudentCurriculum-…` 下按用户和实例隔离的目录。运行 `Check.cmd` 查看数据的实际位置。
- 实例目录中的 `data` 为数据库，`engine` 为运行环境与编译结果，`logs` 为应用日志，`instance.json` 保存当前 Windows 用户加密的凭据。该目录仅供本机使用，不应纳入版本控制。
- 首次启动会创建专属数据库和受限应用账户，导入 [数据库结构](../db/mysql_init.sql) 与 [演示数据](../db/demo.sql)。脚本仅在新库中生成初始密码和散列。学生身份证号、教师电话和学院联系电话是演示资料。审计表从空表开始。
- 修改 Java、JSP 或前端资源后，先运行 `Stop.cmd` 再运行 `Start.cmd`。启动器按源码内容识别新版本。初始化 SQL 只在建库时执行，修改样例后请用新实例测试。组件版本更新也应使用新的实例，旧数据会保留。

### 常见问题

| 现象 | 处理方法 |
| --- | --- |
| 下载失败、依赖缺失 | 运行 `Check.cmd` 确认缺失项，按清单准备离线缓存。下载失败可以重试，已经通过校验的文件可复用。 |
| 文件校验失败 | 核对原始文件名及 SHA-256，重新获取对应文件。不要把未知文件的摘要直接改入清单。 |
| MySQL 无法加载 | 确认使用 64 位 Windows 和可用的 Microsoft Visual C++ x64 运行库，检查可用磁盘空间及实例内的 `data/demo.err`。 |
| 浏览器没有打开 | 使用启动窗口的实际地址，或运行 `Check.cmd` 检查。本机已有 Tomcat 或 MySQL 可以继续运行。 |
| 忘记已修改的密码 | 旧初始密码不会恢复已改密账号。需要重新体验时另建实例，保留原有数据。 |
| 编译或启动失败 | 检查控制台提示、实例内的 `logs/web.err.log` 和 `engine/tomcat/logs`。勿直接删除数据目录。 |

## 使用自己的开发环境

以下方式供需要修改代码、接入独立开发实例的用户使用。日常本机演示使用根目录的 `Start.cmd` 即可。请设置 JAVA_HOME、CATALINA_HOME 和 MySQL 客户端路径。在开发用 PowerShell 中执行。

```powershell
$jdk = $env:JAVA_HOME
$tomcat = $env:CATALINA_HOME
$mysql = (Get-Command mysql.exe -ErrorAction Stop).Source
```

若没有将 mysql.exe 加入 PATH，可以直接为 `$mysql` 指定其完整路径。开发环境的 Tomcat 要与其他项目分开。这些配置脚本只面向 Windows 本机的 MySQL。建议先启动一个单独的 PowerShell 窗口，执行完毕后关闭该窗口。若脚本策略限制执行，可在当前窗口使用 `Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned`，不需要改系统级策略。

只更新代码时让 MySQL 保持运行。下面命令只切换本应用，编译失败时旧应用目录会保留。普通重部署不需要数据库管理密码。

```powershell
& .\scripts\stop-tomcat.ps1 -JavaHome $jdk -TomcatHome $tomcat
& .\scripts\deploy-tomcat.ps1 -JavaHome $jdk -TomcatHome $tomcat
& .\scripts\start-tomcat.ps1 -JavaHome $jdk -TomcatHome $tomcat
```

通过项目脚本启动时日志位于 `$tomcat\logs\server.err.log`。Tomcat 的应用日志位于 `$tomcat\logs\localhost.*.log`。构建命令加 `-BuildOnly` 会在 Tomcat 的 releases 下生成待部署目录，不切换运行版本。

## 新环境

使用 Windows PowerShell 5.1 或 PowerShell 7、带 javac 的 JDK、Tomcat 9 与 MySQL 8.0。测试使用 Java 21、Tomcat 9.0.125、MySQL 8.0.46。Tomcat 10 及以上使用不同的 Servlet 命名空间。数据库必须能执行窗口函数和 CHECK 约束。MySQL 服务应已在本机启动，使用 utf8mb4。设置启动脚本引用的 Tomcat HTTP Connector 的 `address="127.0.0.1"`，保留本地关停端口。部署前停止目标 Tomcat。

构建脚本按同一份依赖清单准备 Connector/J 8.0.33 和 Bouncy Castle bcprov-jdk18on 1.87，校验 SHA-256 并将 JDBC 驱动放到 Tomcat 的 lib。不要同时在应用目录和容器目录放置多个版本的驱动。

先按新环境替换上面的路径。以下命令只适用于未使用的库名、应用账号及专用 Tomcat。使用 `Read-Host` 输入密码，避免将密码写入命令历史。

```powershell
$env:MYSQL_PWD = [Net.NetworkCredential]::new('',(Read-Host 'MySQL 管理密码' -AsSecureString)).Password
try {
    $env:SCS_FIRST_PASSWORD = [Net.NetworkCredential]::new('',(Read-Host 'A001 初始密码' -AsSecureString)).Password
    & .\scripts\setup-local.ps1 -MysqlExe $mysql -JavaHome $jdk -TomcatHome $tomcat -Database school_new -AppUser scs_new
} finally {
    $env:MYSQL_PWD = $null
    $env:SCS_FIRST_PASSWORD = $null
}
```

默认创建空白系统和 A001。需要演示数据时，省略设置 A001 初始密码的那一行，在 setup-local 命令末尾加 `-Demo`。根据提示输入演示初始密码，输入时不回显（10 到 128 字符）。非交互调用可以预先设置 `SCS_DEMO_PASSWORD`，使用后及时清除。两者只选其一。init-db.ps1 检测到同名库会拒绝执行。SQL 文件不包含删库、覆盖旧表或创建固定口令账号的操作。不要在原有库中手工导入演示数据。

## 从课程设计原版升级

1. 备份整个原项目、已部署应用及运行配置。停止旧应用，确认没有其他写入者。使用 mysqldump 连同存储过程、触发器和事件一起导出。在隔离库恢复，先演练 17 张原始表的数据核对和升级。
2. 在 PowerShell 中按上文方式临时设置 `MYSQL_PWD`。传入目标库和独立、受保护的备份目录。按当前环境修改路径和账号。
3. 脚本在执行结构变更前再次生成带 SHA-256 的数据库备份。只有源库满足预检条件才开始。MySQL 的结构变更不能整体用事务回滚，若检测到部分迁移会停止，应先在独立环境恢复备份并检查。
4. 迁移记录 1 至 4 齐全后，脚本会跳过结构变更，只迁移仍为旧格式的密码并校验学分。部署新版本时用 `-ExistingDatabase`，禁止加载演示数据。首次配置完成后使用普通重部署命令。切换完成检查原有高权限应用账号是否仅由本系统使用，确认后锁定旧账号。

```powershell
$env:MYSQL_PWD = [Net.NetworkCredential]::new('',(Read-Host 'MySQL 管理密码' -AsSecureString)).Password
try {
    & .\scripts\upgrade-db.ps1 -MysqlExe $mysql -JavaHome $jdk -Database school_legacy -BackupDirectory (Join-Path $env:LOCALAPPDATA 'StudentCurriculum\legacy-backups')
    & .\scripts\setup-local.ps1 -MysqlExe $mysql -JavaHome $jdk -TomcatHome $tomcat -Database school_legacy -AppUser scs_upgraded -ExistingDatabase
} finally {
    $env:MYSQL_PWD = $null
}
```

应用账号仅允许本地访问业务库，具有查询和所需业务表写入权限，删除仅开放给选课情况，操作日志只能增加和读取，可执行更新已修学分过程。建表、授权、备份和升级使用单独的数据库管理身份。

## 界面更新

更新界面时将 Java 页面类、`WebContent/WEB-INF/screen.jsp` 和 `WebContent/assets` 作为同一版本部署。此版工作台沿用迁移版本 1 至 4，无需初始化或导入数据库。首次登录仍进入改密页面，其余登录成功后进入 `Workspace`。原有角色页面地址保持不变。验证时请同时查看控制台和网络面板，确认本地 SVG、CSS 和 JS 资源加载成功。浏览器缓存旧资源时可以使用 `Ctrl + F5`。

## 验证与回退

升级后执行以下只读 SQL。依次检查版本、学分差异、编号映射和重复选课。原始样例预期版本 1 至 4，无学分差异，共 14 条旧编号映射，无重复选课。

```sql
SELECT * FROM 迁移记录 ORDER BY 版本;
SELECT s.学号,s.已修学分总数,v.学分 FROM 学生 s JOIN 学分汇总 v USING(学号) WHERE s.已修学分总数<>v.学分;
SELECT 原开课编号,开课编号,开课学年 FROM 开课情况 WHERE 原开课编号 IS NOT NULL;
SELECT 学号,课程编号,开课学年,开课学期+0,COUNT(*) FROM 选课情况
 GROUP BY 学号,课程编号,开课学年,开课学期 HAVING COUNT(*)>1;
```

相同数据库结构下只回退应用时，停止 Tomcat，保留当前应用目录，恢复 releases 中匹配该结构的上一个版本，并重新启动验证。原版应用和新版数据库结构不兼容，跨版本回退需同时恢复应用、配置和数据库。先保留升级后的最新数据，在独立 MySQL 实例中新建同名库，导入原版 SQL，配合原版部署副本和启动脚本验证。确认数量、成绩和账号均正确后再切换。旧备份含原始密码和学籍信息，不要提交版本库、发送给他人或放在 webapps 中。

## 检查准备提交的内容

本机配置、依赖缓存、数据库副本和日志不需要提交。仓库中仅保留演示种子、建表和迁移 SQL。将需要提交的变更暂存后，可在项目根目录执行以下只读检查。

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\CheckIndex.ps1
~~~

脚本直接检查 Git 索引中的文件和演示数据摘要，不会上传内容。新增文件类型或更换演示数据后，请先人工核对，再调整检查清单或摘要。脚本无法判断所有字段是否属于真实个人，也不检查历史提交和提交者身份。提交前另行确认 Git 作者名和邮箱适合公开。

## 自动化回归

测试会改密、开课、录分、切换学期并创建临时用户。使用独立的 Tomcat 9，HTTP 和关停端口分别设置为 18080、18005，HTTP 绑定 127.0.0.1。使用全新的 `scs_qa_数字` 演示库和 `scs_qa数字` 账号，脚本按专用 Tomcat 的受保护配置核对 MySQL 端口，示例为 3306。测试机器需要 Node.js、Node 模块 playwright 和 Microsoft Edge。安装目录或 NODE_PATH 需让 Node 能解析 playwright。在环境变量 `SCS_QA_TOMCAT_HOME` 中配置专用测试服务器，或直接为 `$qaTomcat` 指定其目录。

```powershell
$qaTomcat = $env:SCS_QA_TOMCAT_HOME
$env:MYSQL_PWD = [Net.NetworkCredential]::new('',(Read-Host 'MySQL 管理密码' -AsSecureString)).Password
try {
    $testPassword = [guid]::NewGuid().ToString('N') + 'X!7'
    $env:SCS_DEMO_PASSWORD = $testPassword
    & .\scripts\setup-local.ps1 -MysqlExe $mysql -JavaHome $jdk -TomcatHome $qaTomcat -Database scs_qa_001 -AppUser scs_qa001 -Demo
    $env:SCS_DEMO_PASSWORD = $testPassword
    & .\scripts\test-local.ps1 -TomcatHome $qaTomcat -JavaHome $jdk
} finally {
    $env:MYSQL_PWD = $null
    $env:SCS_DEMO_PASSWORD = $null
    $testPassword = $null
}
```

测试入口会检查数据库名、账号、连接 URL、监听端口及 Tomcat 进程所属目录。CoreTest 检查并发、事务回滚及数据库约束。WebTest 检查三个角色的导航、列表、身份证号显示与角色边界、排名、报表和移动端。InterfaceTest 使用三个演示身份检查工作台链接、9 种窗口宽度、菜单搜索、深浅主题、筛选翻页、表单弹窗和报表多选。TimetableTest 在恢复默认演示课表的独立测试环境里核对 14 个时段和三种选课组合，临时调整时段来检查并发提交、旧页面提交、边界重叠及教师和学生的排课冲突。最后退掉本次测试所选的课程，恢复原演示时段。WorkflowTest 覆盖新增师生、开课退课、成绩、补考、换学期和停用后历史保留。可将 SCS_SCREEN_DIR 指向已有的本机私有目录以保存截图和打印预览 PDF。测试完成后停止隔离 Tomcat，核对并清理本次新建的临时库及测试账号。每轮测试都应从新的演示库开始。
