# pano.Tests.ps1 - beyin pano sarmalayicisinin sozlesmesi (2026-10-04, plan #13/#14).
#
# AgentChef'e bagimli DEGIL: sahte bir coordination-board.mjs aldigi argumanlari JSON
# olarak geri yazar; boylece --state/--json enjeksiyonu, koordinator varsayilani,
# hata gecisi ve pano.md turetimi AgentChef kurulu olmadan da dogrulanir.
# Okuma katmani (Get-BeyinPanoDurum) sema v3-v5 ornekleriyle test edilir.

$panoScript = Join-Path $PSScriptRoot 'pano.ps1'
$vault = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$powershell = (Get-Command powershell.exe -ErrorAction Stop).Source
. (Join-Path $vault 'motor\hooks\lib.ps1')

function New-SahteAgentChef {
    param([string]$Kok)
    New-Item -ItemType Directory -Force -Path (Join-Path $Kok 'scripts') | Out-Null
    [IO.File]::WriteAllText((Join-Path $Kok 'package.json'), '{"name":"agentchef","version":"1.10.0"}', (New-Object Text.UTF8Encoding $false))
    # .mjs = ESM: require() yok, import kullanilir (ilk surum require ile exit 1 veriyordu).
    $js = @'
import fs from "node:fs";
const args = process.argv.slice(2);
const cmd = args[0];
if (cmd === "fail") { process.stderr.write(JSON.stringify({ ok: false, error: "sahte hata" }) + "\n"); process.exit(1); }
const stateIdx = args.indexOf("--state");
const state = stateIdx >= 0 ? args[stateIdx + 1] : null;
if (state && (cmd === "init" || cmd === "create")) {
  const cur = fs.existsSync(state) ? JSON.parse(fs.readFileSync(state, "utf8")) : { schemaVersion: 3, revision: 0, tasks: [] };
  if (cmd === "create") {
    const g = (k) => { const i = args.indexOf(k); return i >= 0 ? args[i + 1] : null; };
    cur.tasks.push({ id: g("--id"), title: g("--title"), ownerCoordinator: g("--owner-coordinator"), status: "todo",
      owner: g("--owner-agent") ? { agent: g("--owner-agent"), session: g("--owner-session") } : null,
      writeScope: g("--write-repo") ? { repo: g("--write-repo"), paths: (g("--write-paths") || "").split(",").filter(Boolean) } : null,
      leaseUntil: null, brief: null, evidence: [], handoffs: [], reports: [] });
  }
  fs.writeFileSync(state, JSON.stringify(cur, null, 2));
}
process.stdout.write(JSON.stringify({ ok: true, echo: args }) + "\n");
'@
    [IO.File]::WriteAllText((Join-Path $Kok 'scripts\coordination-board.mjs'), $js, (New-Object Text.UTF8Encoding $false))
}

Describe 'beyin pano sarmalayicisi' {
    BeforeEach {
        $script:kok = Join-Path $TestDrive ('ac-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        New-SahteAgentChef -Kok $script:kok
        $script:testVault = Join-Path $TestDrive ('vault-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        # gercek motoru kullanan sahte vault: lib + pano + bos state klasoru
        New-Item -ItemType Directory -Force -Path (Join-Path $script:testVault 'motor\hooks'), (Join-Path $script:testVault 'motor\scripts\.state'), (Join-Path $script:testVault '10-command-center') | Out-Null
        Copy-Item (Join-Path $vault 'motor\hooks\lib.ps1') (Join-Path $script:testVault 'motor\hooks\lib.ps1')
        Copy-Item (Join-Path $vault 'motor\hooks\lib-hizli.ps1') (Join-Path $script:testVault 'motor\hooks\lib-hizli.ps1')
        Copy-Item (Join-Path $vault 'motor\hooks\gizli-desenler.json') (Join-Path $script:testVault 'motor\hooks\gizli-desenler.json')
        Copy-Item $panoScript (Join-Path $script:testVault 'motor\scripts\pano.ps1')
        New-Item -ItemType Directory -Force -Path (Join-Path $script:testVault 'motor\scripts\codex-kanal') | Out-Null
        Copy-Item (Join-Path $vault 'motor\scripts\codex-kanal\*.ps1') (Join-Path $script:testVault 'motor\scripts\codex-kanal')
        Set-Content -Path (Join-Path $script:testVault '.beyin-version') -Value '1.0.0'
        $env:BEYIN_AGENTCHEF_KOK = $script:kok
    }
    AfterEach { $env:BEYIN_AGENTCHEF_KOK = $null }

    It '--state ve --json otomatik eklenir; create koordinatoru varsayilandan alir' {
        $out = & $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:testVault 'motor\scripts\pano.ps1') -Vault $script:testVault create --id TASK-1 --title 'deneme' 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0
        $j = ($out -split "`n" | Where-Object { $_ -like '{*' } | Select-Object -First 1) | ConvertFrom-Json
        # Pester 3.4'te 'Should Contain' DOSYA icerigi iddiasidir; dizi icin -contains.
        ($j.echo -contains '--state') | Should Be $true
        ($j.echo -contains '--json') | Should Be $true
        ($j.echo -contains '--owner-coordinator') | Should Be $true
        $j.echo[($j.echo.IndexOf('--owner-coordinator') + 1)] | Should Be 'leadership_coordinator'
        $j.echo[($j.echo.IndexOf('--state') + 1)] | Should Be (Join-Path $script:testVault 'motor\scripts\.state\board.json')
    }

    It '-Koordinator kisa adi tamamlar, gecersiz adi reddeder (exit 2)' {
        $out = & $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:testVault 'motor\scripts\pano.ps1') -Vault $script:testVault -Koordinator qa create --id TASK-2 --title 'qa' 2>&1 | Out-String
        $j = ($out -split "`n" | Where-Object { $_ -like '{*' } | Select-Object -First 1) | ConvertFrom-Json
        $j.echo[($j.echo.IndexOf('--owner-coordinator') + 1)] | Should Be 'qa_coordinator'
        $out2 = & $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:testVault 'motor\scripts\pano.ps1') -Vault $script:testVault -Koordinator yok create --id TASK-3 --title 'x' 2>&1 | Out-String
        $LASTEXITCODE | Should Be 2
        $out2 | Should Match 'gecersiz koordinator'
    }

    It 'mutasyon sonrasi pano.md turetilir ve acik karti listeler; node hatasi aynen gecer (exit 1)' {
        & $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:testVault 'motor\scripts\pano.ps1') -Vault $script:testVault create --id TASK-9 --title 'turev' --owner-agent codex --write-repo Beyin --write-paths motor/x.ps1 2>&1 | Out-Null
        $md = Join-Path $script:testVault '10-command-center\pano.md'
        (Test-Path -LiteralPath $md) | Should Be $true
        (Get-Content -LiteralPath $md -Raw -Encoding UTF8) | Should Match 'TASK-9'
        (Get-Content -LiteralPath $md -Raw -Encoding UTF8) | Should Match 'Beyin: motor/x.ps1'
        $err = & $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:testVault 'motor\scripts\pano.ps1') -Vault $script:testVault fail 2>&1 | Out-String
        $LASTEXITCODE | Should Be 1
        $err | Should Match 'sahte hata'
    }

    It 'Get-BeyinPanoDurum acik kartlari sayar ve bu projeye yazanlari ayirir' {
        $p = Get-BeyinPaths -Vault $script:testVault
        $state = @{ schemaVersion = 3; revision = 2; tasks = @(
            @{ id = 'TASK-A'; title = 'a'; status = 'in_progress'; owner = @{ agent = 'codex'; session = 's' }; writeScope = @{ repo = 'Beyin'; paths = @('motor/a.ps1') }; leaseUntil = '2030-01-01T00:00:00Z'; brief = 'x'; evidence = @() },
            @{ id = 'TASK-B'; title = 'b'; status = 'todo'; owner = $null; writeScope = @{ repo = 'ornek-proje'; paths = @('src/x.ts') }; leaseUntil = $null; brief = $null; evidence = @() },
            @{ id = 'TASK-C'; title = 'c'; status = 'done'; owner = $null; writeScope = $null; leaseUntil = $null; brief = $null; evidence = @() }
        ) } | ConvertTo-Json -Depth 6
        [IO.File]::WriteAllText($p.Board, $state, (New-Object Text.UTF8Encoding $false))
        $d = Get-BeyinPanoDurum -Paths $p -Proje 'beyin'
        $d.Acik | Should Be 2
        $d.Surecte | Should Be 1
        @($d.BuProje).Count | Should Be 1
        $d.BuProje[0].id | Should Be 'TASK-A'
        $d.Satir | Should Match '^Pano: 2 acik, 1 bu projede \(TASK-A codex/in_progress\)\.$'
    }

    It 'Get-BeyinPanoDurum v4 ve v5 panolarini okur' {
        $p = Get-BeyinPaths -Vault $script:testVault
        foreach ($surum in 4, 5) {
            $state = @{ schemaVersion = $surum; revision = 1; tasks = @(
                @{ id = "TASK-V$surum"; title = 'ileri sema'; status = 'blocked'; owner = $null; writeScope = $null; leaseUntil = $null; brief = $null; evidence = @() }
            ) } | ConvertTo-Json -Depth 6
            [IO.File]::WriteAllText($p.Board, $state, (New-Object Text.UTF8Encoding $false))
            $d = Get-BeyinPanoDurum -Paths $p
            $d.Var | Should Be $true
            $d.Acik | Should Be 1
            $d.Kartlar[0].id | Should Be "TASK-V$surum"
        }
    }

    It 'tara reports expired lease, old review/history and dead channel pid without transitions' {
        $p=Get-BeyinPaths -Vault $script:testVault
        $old=[datetime]::UtcNow.AddDays(-3).ToString('o')
        $tasks=@(
            @{id='TASK-LEASE';title='lease';status='in_progress';leaseUntil=[datetime]::UtcNow.AddDays(-1).ToString('o');createdAt=$old;updatedAt=[datetime]::UtcNow.ToString('o');history=@(@{at=[datetime]::UtcNow.ToString('o')})},
            @{id='TASK-REVIEW';title='review';status='review';leaseUntil=$null;createdAt=$old;updatedAt=$old;history=@(@{at=$old})},
            @{id='TASK-IDLE';title='idle';status='in_progress';leaseUntil=$null;createdAt=$old;updatedAt=$old;history=@(@{at=$old})}
        )
        $state=@{schemaVersion=5;revision=3;tasks=$tasks}|ConvertTo-Json -Depth 8
        [IO.File]::WriteAllText($p.Board,$state,(New-Object Text.UTF8Encoding $false))
        $channelState=Join-Path $script:testVault 'motor/scripts/.state/codex-kanal';New-Item -ItemType Directory -Force $channelState|Out-Null
        $id='CK-11111111111111111111111111111111'
        $record=@{Owner='beyin-codex-kanal-v1';Id=$id;Status='running';Pid=2147483647;ProcessStart='2000-01-01T00:00:00Z';RootPid=2147483647;RootStart='2000-01-01T00:00:00Z';Engine='codex';Backend='exec';ArchivedAt=$null;Error=''}|ConvertTo-Json -Depth 5
        [IO.File]::WriteAllText((Join-Path $channelState ($id+'.json')),$record,(New-Object Text.UTF8Encoding $false))
        $out=& $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:testVault 'motor/scripts/pano.ps1') -Vault $script:testVault tara 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0
        $out | Should Match 'TASK-LEASE'; $out | Should Match 'lease expired'
        $out | Should Match 'TASK-REVIEW'; $out | Should Match 'review > 2 days'
        $out | Should Match 'TASK-IDLE'; $out | Should Match 'no event > 1 day'
        $out | Should Match $id; $out | Should Match 'dead PID'
        (Get-Content $p.Board -Raw) | Should Be $state
        ((Get-Content (Join-Path $channelState ($id+'.json')) -Raw)|ConvertFrom-Json).Status | Should Be 'running'
    }

    It 'Get-BeyinAgentChefKok package.json surumunu okur' {
        $kok = Get-BeyinAgentChefKok
        $kok.Yol | Should Be $script:kok
        $kok.Surum | Should Be '1.10.0'
    }
}

Describe 'beyin pano insan onayi kapisi (2026-10-06)' {
    BeforeEach {
        $script:kok = Join-Path $TestDrive ('ac-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        New-SahteAgentChef -Kok $script:kok
        $script:testVault = Join-Path $TestDrive ('vault-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        New-Item -ItemType Directory -Force -Path (Join-Path $script:testVault 'motor\hooks'), (Join-Path $script:testVault 'motor\scripts\.state'), (Join-Path $script:testVault '10-command-center') | Out-Null
        Copy-Item (Join-Path $vault 'motor\hooks\lib.ps1') (Join-Path $script:testVault 'motor\hooks\lib.ps1')
        Copy-Item (Join-Path $vault 'motor\hooks\lib-hizli.ps1') (Join-Path $script:testVault 'motor\hooks\lib-hizli.ps1')
        Copy-Item (Join-Path $vault 'motor\hooks\gizli-desenler.json') (Join-Path $script:testVault 'motor\hooks\gizli-desenler.json')
        Copy-Item $panoScript (Join-Path $script:testVault 'motor\scripts\pano.ps1')
        Set-Content -Path (Join-Path $script:testVault '.beyin-version') -Value '1.0.0'
        $env:BEYIN_AGENTCHEF_KOK = $script:kok
        $env:BEYIN_PANO_ONAY = $null
    }
    AfterEach { $env:BEYIN_AGENTCHEF_KOK = $null; $env:BEYIN_PANO_ONAY = $null }

    It 'onaysiz done reddedilir (exit 5, node cagrilmaz); onayla gecer; ikinci kullanim reddedilir' {
        $ps = Join-Path $script:testVault 'motor\scripts\pano.ps1'
        $o1 = & $powershell -NoProfile -ExecutionPolicy Bypass -File $ps -Vault $script:testVault transition --task TASK-5 --status done --verified-by qa 2>&1 | Out-String
        $k1 = $LASTEXITCODE
        $tp = Get-BeyinPaths -Vault $script:testVault
        $null = Add-BeyinOnay -Paths $tp -TaskId 'TASK-5' -Kanal 'sohbet'
        $o2 = & $powershell -NoProfile -ExecutionPolicy Bypass -File $ps -Vault $script:testVault transition --task TASK-5 --status done --verified-by qa 2>&1 | Out-String
        $k2 = $LASTEXITCODE
        $o3 = & $powershell -NoProfile -ExecutionPolicy Bypass -File $ps -Vault $script:testVault transition --task TASK-5 --status done --verified-by qa 2>&1 | Out-String
        $k3 = $LASTEXITCODE
        $k1 | Should Be 5
        $o1 | Should Match 'insan onayi yok: TASK-5'
        ($o1 -match '"echo"') | Should Be $false
        $k2 | Should Be 0
        $o2 | Should Match '"echo"'
        $k3 | Should Be 5
    }
    It 'BEYIN_PANO_ONAY=kapali iken eski davranis; review gecisi onay istemez' {
        $ps = Join-Path $script:testVault 'motor\scripts\pano.ps1'
        $null = & $powershell -NoProfile -ExecutionPolicy Bypass -File $ps -Vault $script:testVault transition --task TASK-6 --status review 2>&1 | Out-String
        $k1 = $LASTEXITCODE
        $env:BEYIN_PANO_ONAY = 'kapali'
        $null = & $powershell -NoProfile -ExecutionPolicy Bypass -File $ps -Vault $script:testVault transition --task TASK-6 --status done --verified-by qa 2>&1 | Out-String
        $k2 = $LASTEXITCODE
        $k1 | Should Be 0
        $k2 | Should Be 0
    }
    It 'terminal kanali etkilesimsiz kabukta reddedilir (exit 5)' {
        $ps = Join-Path $script:testVault 'motor\scripts\pano.ps1'
        $o = 'x' | & $powershell -NoProfile -ExecutionPolicy Bypass -File $ps -Vault $script:testVault onayla TASK-7 2>&1 | Out-String
        $LASTEXITCODE | Should Be 5
        $o | Should Match 'etkilesimli terminalde'
    }
}

Describe 'pano: node ciktisi UTF-8 cozulur (2026-12-28)' {
    It 'node yalniz Invoke-BeyinNodeUtf8 ile cagrilir (ciplak cagri OEM konsolda Turkce ciktiyi bozar)' {
        $agac = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'pano.ps1'), [ref]$null, [ref]$null)
        $komutlar = @($agac.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $true))
        @($komutlar | Where-Object { $_.CommandElements[0].Extent.Text -eq '$nodeExe' }).Count | Should Be 0
        @($komutlar | Where-Object { $_.GetCommandName() -eq 'Invoke-BeyinNodeUtf8' }).Count | Should BeGreaterThan 0
    }
}
