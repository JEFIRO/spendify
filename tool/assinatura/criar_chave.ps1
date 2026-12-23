# Cria a chave que assina a versão final do app. Roda uma vez só, na raiz do
# projeto:
#
#   powershell -ExecutionPolicy Bypass -File tool\assinatura\criar_chave.ps1
#
# A senha é digitada aqui e não aparece na tela nem no histórico. Ela fica em
# android\key.properties, que o git ignora.
#
# Guarde uma cópia da chave e da senha fora deste computador. Sem elas não dá
# para atualizar o app de quem já instalou: cada um teria que desinstalar.
param(
  [string]$Pasta = (Join-Path $env:USERPROFILE 'chaves'),
  [string]$Propriedades = 'android\key.properties',
  [securestring]$Senha
)
$ErrorActionPreference = 'Stop'
$alias = 'financas'
$chave = Join-Path $Pasta 'financas-release.jks'

if (-not (Test-Path 'pubspec.yaml')) { throw 'Rode na raiz do projeto.' }
# Nunca por cima: uma chave perdida não se refaz.
foreach ($f in $chave, $Propriedades) {
  if (Test-Path $f) { throw "Já existe: $f. Nada foi alterado." }
}

$keytool = @(
  "$env:JAVA_HOME\bin\keytool.exe",
  "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $keytool) { throw 'Não achei o keytool. Instale o Android Studio.' }

function ConvertTo-Texto([securestring]$s) {
  (New-Object Net.NetworkCredential('', $s)).Password
}
if (-not $Senha) {
  $Senha = Read-Host 'Crie uma senha (8 ou mais, sem acento)' -AsSecureString
  $outra = Read-Host 'Repita a senha' -AsSecureString
  if ((ConvertTo-Texto $Senha) -cne (ConvertTo-Texto $outra)) {
    throw 'As senhas não batem. Nada foi criado.'
  }
}
$texto = ConvertTo-Texto $Senha
if ($texto -cnotmatch '^[\x21-\x7E]{8,}$') {
  throw 'Use 8 ou mais letras, números ou símbolos, sem acento nem espaço.'
}

New-Item -ItemType Directory -Force $Pasta | Out-Null
try {
  # Por variável de ambiente, para a senha não ficar na linha de comando.
  $env:FINANCAS_SENHA = $texto
  # O keytool conta o que fez pela saída de erro, e o PowerShell trataria isso
  # como falha. Quem diz se deu certo é o código de saída.
  $ErrorActionPreference = 'Continue'
  & $keytool -genkeypair -keystore $chave -storetype PKCS12 -alias $alias `
    -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=devjefiro, C=BR' `
    -storepass:env FINANCAS_SENHA -keypass:env FINANCAS_SENHA
  if ($LASTEXITCODE -ne 0) { throw 'O keytool não criou a chave.' }
  $detalhe = & $keytool -list -v -keystore $chave -alias $alias `
    -storepass:env FINANCAS_SENHA
  if ($LASTEXITCODE -ne 0) { throw 'A chave foi criada, mas não abre.' }
} finally {
  $ErrorActionPreference = 'Stop'
  Remove-Item Env:FINANCAS_SENHA -ErrorAction SilentlyContinue
}

# ASCII sem BOM: com BOM, o Java leria o nome da primeira linha errado.
$valor = $texto.Replace('\', '\\')
[IO.File]::WriteAllText(
  [IO.Path]::GetFullPath((Join-Path (Get-Location) $Propriedades)),
  "storeFile=$($chave.Replace('\', '/'))`nkeyAlias=$alias`n" +
  "storePassword=$valor`nkeyPassword=$valor`n",
  [Text.Encoding]::ASCII)

$sha1 = ($detalhe | Select-String 'SHA1:\s*([0-9A-F:]+)').Matches[0].Groups[1].Value
Write-Host ''
Write-Host "Chave criada em $chave"
Write-Host "SHA-1: $sha1"
Write-Host ''
Write-Host 'Falta:'
Write-Host '1. Copiar a chave e a senha para um lugar seguro fora deste computador.'
Write-Host '2. Cadastrar esse SHA-1 no Google Cloud (docs\CONFIG_GOOGLE_AUTH.md, passo 2.2).'
Write-Host '   Sem isso, "Entrar com Google" falha na versão final.'
