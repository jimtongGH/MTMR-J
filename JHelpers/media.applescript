-- 主界面"正在播放"：Safari 网页视频 + Apple Music / Spotify。mediad 启动时编译一次，之后只调用处理器：
--   mediaState()  每秒或有事件时查一次，结果写进 .media-now（主界面只读这个缓存）
--   act(cmd)      主界面点按：toggle / next / prev，作用在 pick() 选中的那一个，所以点的永远是显示的那个
-- 选谁只在 pick() 里写一次
-- 返回：来源<tab>状态<tab>文字，比如 "video	P	0:39 / 6:34"、"music	S	歌名 – 歌手"；都没有返回空
-- 显示谁（视频只在你看着它的时候优先）：
--   1. 前台是 Safari、眼前的标签页有视频：视频在放 → 视频；视频暂停、音乐在放 → 音乐；视频暂停、音乐也没放 → 视频（方便接着放）
--   2. 前台是音乐 App → 它
--   3. 不在视频页：有音乐（放着或暂停）→ 音乐；没有音乐才显示别处的视频
--   都没有就整项不显示
-- 整段放进处理器：变量都是局部的。脚本只编译一次反复执行，顶层变量会留到下一次，导致结果卡在旧值
on pick()
-- 故障隔离：对方 App 卡住时最多等 3 秒就放弃（默认要等 2 分钟，会把 mediad 整个卡死）
with timeout of 3 seconds
set js to "(()=>{const vs=[...document.querySelectorAll('video')].filter(v=>v.duration>0&&isFinite(v.duration));const v=vs.find(v=>!v.paused&&!v.ended)||vs.find(v=>v.currentTime>1&&!v.ended);if(!v)return '';const p=n=>String(n).padStart(2,'0');const d=s=>{s=Math.floor(s);const h=Math.floor(s/3600),m=Math.floor(s%3600/60),x=s%60;return (h?h+':'+p(m):m)+':'+p(x)};return (v.paused?'S':'P')+d(v.currentTime)+' / '+d(v.duration)})()"
set vid to ""
set vidTab to missing value
set frontVid to ""
set frontTab to missing value
if application "Safari" is running then
tell application "Safari"
set n to 0
repeat with w in windows
set n to n + 1
try
set t to current tab of w
set r to do JavaScript js in t
if n is 1 and r is not "" then
set frontVid to r
set frontTab to t
end if
if r starts with "P" and vid does not start with "P" then
set vid to r
set vidTab to t
end if
if r starts with "S" and vid is "" then
set vid to r
set vidTab to t
end if
end try
end repeat
end tell
end if
set musM to ""
set musS to ""
if application "Music" is running then
tell application "Music"
set ps to player state
if ps is playing or ps is paused then
try
set musM to (item (((ps is playing) as integer) + 1) of {"S", "P"}) & (get name of current track) & " – " & (get artist of current track)
end try
end if
end tell
end if
try
do shell script "pgrep -xq Spotify"
set musS to run script "tell application \"Spotify\"
if player state is playing then return \"P\" & (name of current track) & \" – \" & (artist of current track)
if player state is paused then return \"S\" & (name of current track) & \" – \" & (artist of current track)
end tell
return \"\""
end try
set mus to ""
set musApp to ""
if musM starts with "P" then
set mus to musM
set musApp to "Music"
else if musS starts with "P" then
set mus to musS
set musApp to "Spotify"
else if musM is not "" then
set mus to musM
set musApp to "Music"
else if musS is not "" then
set mus to musS
set musApp to "Spotify"
end if
set fp to ""
try
set fp to POSIX path of (path to frontmost application)
end try
set src to ""
set cur to ""
set onVideoPage to (fp ends with "/Safari.app/" and frontVid is not "")
if onVideoPage and (frontVid starts with "P" or mus does not start with "P") then
set src to "video"
set cur to frontVid
set vidTab to frontTab
else if fp ends with "/Music.app/" and musM is not "" then
set src to "music"
set cur to musM
set musApp to "Music"
else if fp ends with "/Spotify.app/" and musS is not "" then
set src to "music"
set cur to musS
set musApp to "Spotify"
else if mus is not "" then
set src to "music"
set cur to mus
else if vid is not "" then
set src to "video"
set cur to vid
end if
return {src, cur, musApp, vidTab}
end timeout
end pick

on mediaState()
set {src, cur, musApp, vidTab} to pick()
if cur is "" then return ""
set s to text 2 thru -1 of cur
return src & tab & (character 1 of cur) & tab & s
end mediaState

on act(cmd)
set {src, cur, musApp, vidTab} to pick()
with timeout of 3 seconds
if src is "video" then
set js to "(()=>{const vs=[...document.querySelectorAll('video')].filter(v=>v.duration>0&&isFinite(v.duration));const v=vs.find(v=>!v.paused&&!v.ended)||vs.find(v=>v.currentTime>1&&!v.ended);if(!v)return;"
if cmd is "toggle" then set js to js & "v.paused?v.play():v.pause()})()"
if cmd is "next" then set js to js & "v.currentTime=Math.min(v.duration,v.currentTime+10)})()"
if cmd is "prev" then set js to js & "v.currentTime=Math.max(0,v.currentTime-10)})()"
tell application "Safari" to do JavaScript js in vidTab
else if src is "music" then
if musApp is "Music" then
tell application "Music"
if cmd is "toggle" then playpause
if cmd is "next" then next track
if cmd is "prev" then previous track
end tell
else
if cmd is "toggle" then run script "tell application \"Spotify\" to playpause"
if cmd is "next" then run script "tell application \"Spotify\" to next track"
if cmd is "prev" then run script "tell application \"Spotify\" to previous track"
end if
end if
end timeout
return ""
end act

return mediaState()
