-- 媒体动作「toggle」，⏯：播放 / 暂停当前显示的那个（视频或音乐）
-- 由 mediad 预先编译好，收到 tbcore media-cmd toggle 时执行；整段放进处理器，变量都是局部的
on act()
-- 故障隔离：对方 App 卡住时最多等 3 秒就放弃（默认要等 2 分钟，会把 mediad 整个卡死）
with timeout of 3 seconds
-- 主界面"正在播放"：Safari 网页视频 + Apple Music / Spotify
-- 显示谁：前台是音乐 App 就显示音乐、前台是 Safari 且眼前有视频就显示视频；否则显示在放的；都暂停了停留在最后的那个；都没有就整项不显示
-- 点一下：播放 / 暂停
set js to "(()=>{const vs=[...document.querySelectorAll('video')].filter(v=>v.duration>0&&isFinite(v.duration));const v=vs.find(v=>!v.paused&&!v.ended)||vs.find(v=>v.currentTime>1&&!v.ended);return v?(v.paused?'S':'P'):''})()"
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
set lastFile to "@EXTRAS@/.media-last"
set lastSrc to ""
try
set lastSrc to read (POSIX file lastFile)
end try
set fp to ""
try
set fp to POSIX path of (path to frontmost application)
end try
set src to ""
set cur to ""
set byFront to false
if fp ends with "/Music.app/" and musM is not "" then
set src to "music"
set cur to musM
set musApp to "Music"
set byFront to true
else if fp ends with "/Spotify.app/" and musS is not "" then
set src to "music"
set cur to musS
set musApp to "Spotify"
set byFront to true
else if fp ends with "/Safari.app/" and frontVid is not "" then
set src to "video"
set cur to frontVid
set vidTab to frontTab
set byFront to true
else if vid starts with "P" then
set src to "video"
set cur to vid
else if mus starts with "P" then
set src to "music"
set cur to mus
else if lastSrc is "music" and mus is not "" then
set src to "music"
set cur to mus
else if vid starts with "S" then
set src to "video"
set cur to vid
else if mus is not "" then
set src to "music"
set cur to mus
end if
if (cur starts with "P" or byFront) and src is not lastSrc then
try
set fh to open for access (POSIX file lastFile) with write permission
set eof fh to 0
write src to fh
close access fh
on error
try
close access (POSIX file lastFile)
end try
end try
end if
if src is "video" then
tell application "Safari" to do JavaScript "(()=>{const vs=[...document.querySelectorAll('video')].filter(v=>v.duration>0&&isFinite(v.duration));const v=vs.find(v=>!v.paused&&!v.ended)||vs.find(v=>v.currentTime>1&&!v.ended);if(v){v.paused?v.play():v.pause()}})()" in vidTab
else if src is "music" then
if musApp is "Music" then
tell application "Music" to playpause
else
run script "tell application \"Spotify\" to playpause"
end if
end if
end timeout
end act
return act()
