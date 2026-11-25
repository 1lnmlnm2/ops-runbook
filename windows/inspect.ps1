# inspect.ps1 —— Windows 等价巡检：CPU / 内存 / 磁盘 / 关键服务 / 监听端口 / 近 1 小时错误日志。
# 状态词 `[OK]/[WARN]/[FAIL]` 与 bash 版一致；退出码 0/1/2；无管理员权限也能跑，需提权的项标注后跳过。
param(
    [string[]]$Services = @('Dnscache', 'LanmanWorkstation'),
    [int[]]$ListenPorts = @(445),
    [int]$CpuWarn = 70, [int]$CpuCrit = 90,
    [int]$MemWarn = 80, [int]$MemCrit = 90,
    [int]$DiskWarn = 85, [int]$DiskCrit = 95
)
$script:rc = 0

function Report([string]$level, [string]$item, [string]$value, [string]$expect) {
    '{0,-7} {1}: {2} ({3})' -f "[$level]", $item, $value, $expect
    if ($level -eq 'FAIL') { $script:rc = 2 }
    elseif ($level -eq 'WARN' -and $script:rc -lt 1) { $script:rc = 1 }
}

# 1) CPU：取整机平均负载，阈值 70/90 与 bash 版同口径
try {
    $cpu = (Get-CimInstance -ClassName Win32_Processor |
        Measure-Object -Property LoadPercentage -Average).Average
    $cpu = [int][math]::Round([double]$cpu)
    if ($cpu -ge $CpuCrit) { Report 'FAIL' 'CPU 使用率' "${cpu}%" "warn ${CpuWarn}% / crit ${CpuCrit}%" }
    elseif ($cpu -ge $CpuWarn) { Report 'WARN' 'CPU 使用率' "${cpu}%" "warn ${CpuWarn}% / crit ${CpuCrit}%" }
    else { Report 'OK' 'CPU 使用率' "${cpu}%" "warn ${CpuWarn}% / crit ${CpuCrit}%" }
} catch {
    Report 'WARN' 'CPU 使用率' "采集失败: $($_.Exception.Message)" '需人工确认'
}

# 2) 内存：用可用内存反算已用百分比，阈值 80/90
try {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    $total = [double]$os.TotalVisibleMemorySize
    $used = [int][math]::Round((1 - ($os.FreePhysicalMemory / $total)) * 100)
    if ($used -ge $MemCrit) { Report 'FAIL' '内存使用率' "${used}%" "warn ${MemWarn}% / crit ${MemCrit}%" }
    elseif ($used -ge $MemWarn) { Report 'WARN' '内存使用率' "${used}%" "warn ${MemWarn}% / crit ${MemCrit}%" }
    else { Report 'OK' '内存使用率' "${used}%" "warn ${MemWarn}% / crit ${MemCrit}%" }
} catch {
    Report 'WARN' '内存使用率' "采集失败: $($_.Exception.Message)" '需人工确认'
}

# 3) 磁盘：只查固定盘（DriveType=3），每个盘单独一行，阈值 85/95
try {
    Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' | ForEach-Object {
        $pct = if ($_.Size -gt 0) { [int][math]::Round((1 - ($_.FreeSpace / $_.Size)) * 100) } else { 0 }
        $dev = $_.DeviceID -replace ':$', ''
        $expect = "warn ${DiskWarn}% / crit ${DiskCrit}%"
        if ($pct -ge $DiskCrit) { Report 'FAIL' "磁盘 $dev" "${pct}%" $expect }
        elseif ($pct -ge $DiskWarn) { Report 'WARN' "磁盘 $dev" "${pct}%" $expect }
        else { Report 'OK' "磁盘 $dev" "${pct}%" $expect }
    }
} catch {
    Report 'WARN' '磁盘' "采集失败: $($_.Exception.Message)" '需人工确认'
}

# 4) 关键服务：不存在或非 Running 判 FAIL
foreach ($name in $Services) {
    $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
    if ($null -eq $svc) { Report 'FAIL' "服务 $name" '不存在' '期望 Running' }
    elseif ($svc.Status -eq 'Running') { Report 'OK' "服务 $name" 'Running' '期望 Running' }
    else { Report 'FAIL' "服务 $name" "$($svc.Status)" '期望 Running' }
}

# 5) 监听端口：期望监听的必须有人 LISTEN，未监听判 FAIL
try {
    $conn = Get-NetTCPConnection -State Listen -ErrorAction Stop
    foreach ($p in $ListenPorts) {
        $hit = $conn | Where-Object { $_.LocalPort -eq $p } | Select-Object -First 1
        if ($null -ne $hit) { Report 'OK' "端口 $p" "监听中 pid=$($hit.OwningProcess)" '期望监听' }
        else { Report 'FAIL' "端口 $p" '未监听' '期望监听' }
    }
} catch {
    Report 'WARN' '监听端口' "采集失败: $($_.Exception.Message)" '需提权或改用 netstat'
}

# 6) 近 1 小时错误日志：System 日志 Level=1/2，读不到时标注跳过而不是报错退出
try {
    $evt = Get-WinEvent -FilterHashtable @{
        LogName = 'System'; Level = 1, 2; StartTime = (Get-Date).AddHours(-1)
    } -MaxEvents 20 -ErrorAction Stop
    $n = @($evt).Count
    if ($n -gt 0) { Report 'WARN' '近1小时错误日志' "$n 条" '期望 0 条' }
    else { Report 'OK' '近1小时错误日志' '0 条' '期望 0 条' }
} catch {
    if ($_.Exception.Message -match 'No events') {
        Report 'OK' '近1小时错误日志' '0 条' '期望 0 条'
    } else {
        Report 'WARN' '近1小时错误日志' "读取失败: $($_.Exception.Message)" '无权限时跳过'
    }
}

'# 汇总: 退出码 {0}' -f $script:rc
exit $script:rc
