# Compila e publica uma versão nova. Os celulares avisam sozinhos.
# Uso: suba o "version:" do pubspec.yaml e rode  .\publicar.ps1 "O que mudou"
param([Parameter(Mandatory)][string]$Notas)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$repo = 'patrickcbjj/rota-certa'
if ((Get-Content pubspec.yaml -Raw) -notmatch '(?m)^version:\s*([\d.]+)\+(\d+)') { throw 'version: não encontrado no pubspec.yaml' }
$versao, $codigo = $Matches[1], [int]$Matches[2]
if ($codigo -ge 1000) { throw 'O número depois do + precisa ser menor que 1000.' }
if (-not (Test-Path android\key.properties)) { throw 'Falta android\key.properties: sem a assinatura certa ninguém consegue atualizar.' }

flutter test
if ($LASTEXITCODE) { throw 'Testes falharam.' }
flutter build apk --release --split-per-abi
if ($LASTEXITCODE) { throw 'A compilação falhou.' }

$saida = 'build\release'
New-Item -ItemType Directory -Force $saida, apk | Out-Null
$apks = [ordered]@{}
$nomes = [ordered]@{ 'arm64-v8a' = 'RotaCerta.apk'; 'armeabi-v7a' = 'RotaCerta-32bits.apk'; 'x86_64' = 'RotaCerta-x86_64.apk' }
foreach ($abi in $nomes.Keys) {
    $destino = Join-Path $saida $nomes[$abi]
    Copy-Item "build\app\outputs\flutter-apk\app-$abi-release.apk" $destino -Force
    $apks[$abi] = [ordered]@{
        url    = "https://github.com/$repo/releases/download/v$versao/$($nomes[$abi])"
        sha256 = (Get-FileHash $destino -Algorithm SHA256).Hash.ToLower()
    }
}
Copy-Item "$saida\RotaCerta.apk", "$saida\RotaCerta-32bits.apk" apk -Force
[ordered]@{ versao = $versao; codigo = $codigo; notas = $Notas; apks = $apks } |
    ConvertTo-Json -Depth 5 | Set-Content "$saida\versao.json" -Encoding utf8NoBOM

$arquivos = @($nomes.Values | ForEach-Object { "$saida\$_" }) + "$saida\versao.json"
gh release create "v$versao" @arquivos --repo $repo --title "Rota Certa $versao" --notes $Notas --latest
if ($LASTEXITCODE) { throw 'A publicação falhou.' }
