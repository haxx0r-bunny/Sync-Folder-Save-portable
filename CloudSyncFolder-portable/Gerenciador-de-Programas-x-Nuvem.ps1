# =========================================
# Gerenciador de Programas x Nuvem - Portátil e Compatível com EXE
# =========================================

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function Get-BasePath {
    if ($PSScriptRoot -and $PSScriptRoot -ne '') { return $PSScriptRoot }
    return [System.AppDomain]::CurrentDomain.BaseDirectory.TrimEnd('\')
}

$BasePath = Get-BasePath
$JsonFile = Join-Path $BasePath "mapeamentos.json"
$BackupConfigFile = Join-Path $BasePath "backupdir.config"
$LogFilePath = Join-Path $BasePath "gerenciador.log"

function Write-Log {
    param(
        [string]$Mensagem,
        [string]$Nivel = "INFO"
    )
    $dataHora = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $linha = "$dataHora [$Nivel] - $Mensagem"
    Add-Content -Path $LogFilePath -Value $linha
}

function Show-LogViewer {
    if (-not (Test-Path $LogFilePath)) {
        [System.Windows.Forms.MessageBox]::Show("Nenhum arquivo de log encontrado.", "Visualizador de Logs")
        return
    }
    $logs = Get-Content $LogFilePath -Tail 1000 -ErrorAction SilentlyContinue
    $texto = $logs -join "`r`n"

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Visualizador de Logs - Últimas 1000 linhas"
    $form.Width = 900
    $form.Height = 700
    $form.StartPosition = "CenterScreen"

    $textBox = New-Object System.Windows.Forms.TextBox
    $textBox.Multiline = $true
    $textBox.ReadOnly = $true
    $textBox.ScrollBars = "Both"
    $textBox.WordWrap = $false
    $textBox.Dock = "Fill"
    $textBox.Font = New-Object System.Drawing.Font("Consolas",10)
    $textBox.Text = $texto

    $form.Controls.Add($textBox)
    $form.Add_Shown({$form.Activate()})
    $form.ShowDialog() | Out-Null
}

# Validação de permissões de leitura/escrita do diretório
function Test-PastaValidaComPermissao {
    param([string]$caminho)
    if (-not (Test-Path $caminho)) {
        return $false, "Caminho '$caminho' não existe."
    }
    try {
        $acl = Get-Acl -Path $caminho -ErrorAction Stop
        $tmpFile = Join-Path $caminho ([System.Guid]::NewGuid().ToString() + ".tmp")
        New-Item -Path $tmpFile -ItemType File -Force -ErrorAction Stop | Out-Null
        Remove-Item -Path $tmpFile -Force -ErrorAction Stop
        return $true, ""
    } catch {
        return $false, "Sem permissão de gravação/remoção em '$caminho': $_"
    }
}

# Compactação da pasta de backup em ZIP, exclusão após sucesso
function Compactar-PastaBackup {
    param(
        [string]$dirBackup,
        [string]$nomePrograma
    )
    $zipNome = Join-Path (Split-Path $dirBackup) ("$nomePrograma.zip")
    try {
        Compress-Archive -Path "$dirBackup\*" -DestinationPath $zipNome -Force -ErrorAction Stop
        Remove-Item -Path $dirBackup -Recurse -Force -ErrorAction Stop
        Write-Log "Pasta de backup '$dirBackup' compactada para '$zipNome' e pasta original removida." "INFO"
        return $zipNome
    } catch {
        Write-Log "Erro ao compactar pasta de backup '$dirBackup': $_" "ERROR"
        return $null
    }
}

function Load-BackupDir {
    if (Test-Path $BackupConfigFile) {
        $path = Get-Content $BackupConfigFile -Raw
        if ($path -and (Test-Path $path.Trim())) {
            return $path.Trim()
        }
    }
    $default = Join-Path $BasePath "Backups"
    if (-not (Test-Path $default)) {
        New-Item -ItemType Directory -Path $default | Out-Null
    }
    return $default
}

$BackupDir = Load-BackupDir

function Save-BackupDir {
    param([string]$path)
    Set-Content -Path $BackupConfigFile -Value $path -Encoding UTF8
    $global:BackupDir = $path
    if (-not (Test-Path $BackupDir)) {
        New-Item -ItemType Directory -Path $BackupDir | Out-Null
    }
    Write-Log ("Diretório de backup configurado para: $path")
}

function ConvertRelativePathsToAbsolute([System.Collections.Generic.List[PSCustomObject]]$mapeamentos) {
    foreach ($mapeamento in $mapeamentos) {
        if ($mapeamento.NuvemDir -and -not ([System.IO.Path]::IsPathRooted($mapeamento.NuvemDir))) {
            $mapeamento.NuvemDir = Join-Path $BasePath $mapeamento.NuvemDir
        }
    }
    return $mapeamentos
}

function Get-StatusMapeamento {
    param([PSCustomObject]$mapeamento)
    if ([string]::IsNullOrWhiteSpace($mapeamento.LocalDir) -or [string]::IsNullOrWhiteSpace($mapeamento.NuvemDir)) {
        return "Caminho Inválido"
    }
    $localExists = Test-Path $mapeamento.LocalDir
    $nuvemExists = Test-Path $mapeamento.NuvemDir
    $nuvemNotEmpty = $false
    if ($nuvemExists) {
        $nuvemNotEmpty = (Get-ChildItem -Path $mapeamento.NuvemDir -File -Recurse -ErrorAction SilentlyContinue).Count -gt 0
    }
    $isLink = $false
    if ($localExists) {
        $attr = (Get-Item $mapeamento.LocalDir -ErrorAction SilentlyContinue).Attributes
        $isLink = $attr -band [System.IO.FileAttributes]::ReparsePoint
    }
    if ($isLink) {
        return "Link Criado"
    } elseif ($nuvemExists -and $nuvemNotEmpty) {
        return "Na Nuvem"
    } elseif ($localExists) {
        return "Local"
    }
    return "Desconhecido"
}

function Carregar-MapeamentosComStatus {
    $mapeamentos = @(Load-Mapeamentos)
    $mapeamentos = ConvertRelativePathsToAbsolute $mapeamentos
    $mapeamentos | ForEach-Object {
        $_ | Add-Member -NotePropertyName Status -NotePropertyValue (Get-StatusMapeamento $_) -PassThru
    }
}

function Load-Mapeamentos {
    if (Test-Path $JsonFile) {
        $data = Get-Content $JsonFile -Raw | ConvertFrom-Json
        if ($data -is [System.Collections.IEnumerable]) { return @($data) }
        elseif ($data) { return @($data) }
    }
    return @()
}

function Save-Mapeamentos($mapeamentos) {
    $mapeamentosRel = $mapeamentos | ForEach-Object {
        $obj = $_ | Select-Object *
        if ($obj.NuvemDir -and ([System.IO.Path]::IsPathRooted($obj.NuvemDir))) {
            $obj.NuvemDir = Make-RelativePath -from $BasePath -to $obj.NuvemDir
        }
        $obj
    }
    $mapeamentosRel | ConvertTo-Json -Depth 3 | Set-Content $JsonFile -Encoding UTF8
}

function Make-RelativePath {
    param([string]$from, [string]$to)
    $fromUri = New-Object System.Uri((Resolve-Path $from).Path.TrimEnd('\') + '\')
    $toUri = New-Object System.Uri((Resolve-Path $to).Path)
    $relativeUri = $fromUri.MakeRelativeUri($toUri)
    $relativePath = [System.Uri]::UnescapeDataString($relativeUri.ToString())
    return $relativePath -replace '/', '\'
}

function Show-InputBox {
    param(
        [string]$Title = "Digite o nome",
        [string]$Prompt = "Informe o valor:"
    )
    $form = New-Object System.Windows.Forms.Form
    $form.Text = $Title
    $form.Size = New-Object System.Drawing.Size(400,150)
    $form.StartPosition = "CenterScreen"
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Prompt
    $label.AutoSize = $true
    $label.Location = New-Object System.Drawing.Point(10,20)
    $form.Controls.Add($label)
    $textBox = New-Object System.Windows.Forms.TextBox
    $textBox.Size = New-Object System.Drawing.Size(360,20)
    $textBox.Location = New-Object System.Drawing.Point(10,50)
    $form.Controls.Add($textBox)
    $okButton = New-Object System.Windows.Forms.Button
    $okButton.Text = "OK"
    $okButton.Location = New-Object System.Drawing.Point(220,80)
    $okButton.Add_Click({ $form.Tag = $textBox.Text; $form.Close() })
    $form.Controls.Add($okButton)
    $cancelButton = New-Object System.Windows.Forms.Button
    $cancelButton.Text = "Cancelar"
    $cancelButton.Location = New-Object System.Drawing.Point(300,80)
    $cancelButton.Add_Click({ $form.Tag = $null; $form.Close() })
    $form.Controls.Add($cancelButton)
    $form.ShowDialog() | Out-Null
    return $form.Tag
}

function Select-FolderDialog($descricao) {
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = $descricao
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        return $dialog.SelectedPath
    }
    return $null
}

function Ensure-SubfolderInCloudBase {
    param(
        [string]$cloudBase,
        [string]$programName
    )
    $subfolderPath = Join-Path $cloudBase $programName
    if (-not (Test-Path $subfolderPath)) {
        New-Item -ItemType Directory -Path $subfolderPath -Force | Out-Null
        Write-Log "Criada subpasta obrigatória na nuvem: $subfolderPath" "INFO"
    }
    return $subfolderPath
}

function Add-Mapeamento {
    $local = Select-FolderDialog "Selecione a pasta LOCAL"
    if (-not $local) { return }
    $nuvemBase = Join-Path $BasePath "Dados"
    if (-not (Test-Path $nuvemBase)) {
        New-Item -ItemType Directory -Path $nuvemBase | Out-Null
        Write-Log "Criada pasta base 'Dados' na nuvem portátil: $nuvemBase" "INFO"
    }
    $sugestao = Split-Path $local -Leaf
    $name = Show-InputBox -Title "Nome do Programa" -Prompt "Digite um nome sugestivo:"
    if (-not $name) { $name = $sugestao }
    $nuvemAbsolute = Ensure-SubfolderInCloudBase -cloudBase $nuvemBase -programName $name
    $novo = [PSCustomObject]@{
        Nome     = $name
        LocalDir = $local
        NuvemDir = $nuvemAbsolute
    }
    $mapeamentos = @(Load-Mapeamentos)
    $mapeamentos += $novo
    Save-Mapeamentos $mapeamentos
    [System.Windows.Forms.MessageBox]::Show("Mapeamento adicionado!", "Sucesso")
}

function Edit-Mapeamento {
    $mapeamentos = Carregar-MapeamentosComStatus
    if (-not $mapeamentos) {
        [System.Windows.Forms.MessageBox]::Show("Nenhum mapeamento.")
        return
    }
    $escolha = $mapeamentos | Out-GridView -Title "Selecione para editar (Status visível)" -OutputMode Single
    if (-not $escolha) { return }
    $campo = @("Nome","LocalDir","NuvemDir") | Out-GridView -Title "Escolha campo para editar" -OutputMode Single
    if (-not $campo) { return }
    $novoValor = if ($campo -eq "LocalDir" -or $campo -eq "NuvemDir") {
        Select-FolderDialog "Novo caminho para ${campo}"
    } else {
        Show-InputBox -Title "Editar ${campo}" -Prompt "Novo valor:"
    }
    if ($novoValor) {
        foreach ($mapeamento in $mapeamentos) {
            if ($mapeamento.Nome -eq $escolha.Nome) {
                $mapeamento.$campo = $novoValor
                break
            }
        }
        Save-Mapeamentos $mapeamentos
        Write-Log "Mapeamento atualizado: ${escolha.Nome} -> ${campo} alterado" "INFO"
        [System.Windows.Forms.MessageBox]::Show("Atualizado com sucesso!", "Sucesso")
    }
}

function Remove-Mapeamento {
    [System.Windows.Forms.MessageBox]::Show("Dica: Use Ctrl + clique para selecionar múltiplos itens.", "Dica de Seleção")
    $mapeamentos = Carregar-MapeamentosComStatus
    if (-not $mapeamentos) {
        [System.Windows.Forms.MessageBox]::Show("Nenhum mapeamento.")
        return
    }
    $escolha = $mapeamentos | Out-GridView -Title "Selecione para apagar" -OutputMode Multiple
    if (-not $escolha) { return }
    $lista = $escolha.Nome -join ", "
    $confirm = [System.Windows.Forms.MessageBox]::Show("Deseja realmente apagar os mapeamentos: $lista ?", "Confirmação", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
    if ($confirm -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $mapeamentos = (Load-Mapeamentos) | Where-Object { $_.Nome -notin $escolha.Nome }
    Save-Mapeamentos $mapeamentos
    Write-Log "Removidos: $lista" "INFO"
    [System.Windows.Forms.MessageBox]::Show("Apagado com sucesso!", "Sucesso")
}

function Exportar-Dados {
    [System.Windows.Forms.MessageBox]::Show("Dica: Use Ctrl + clique para selecionar múltiplos itens.", "Dica de Seleção")
    $mapeamentos = Carregar-MapeamentosComStatus
    $escolha = $mapeamentos | Out-GridView -Title "Exportar (Local → Nuvem)" -OutputMode Multiple
    if (-not $escolha) {
        [System.Windows.Forms.MessageBox]::Show("Nenhum item selecionado para exportação.", "Aviso")
        return
    }
    $lista = $escolha.Nome -join ", "
    $confirm = [System.Windows.Forms.MessageBox]::Show("Deseja realmente exportar os dados para os programas: $lista ?", "Confirmação", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
    if ($confirm -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $backupExportDir = Join-Path $BackupDir "Backup-Exportar-Dados"
    if (-not (Test-Path $backupExportDir)) { New-Item -ItemType Directory -Path $backupExportDir | Out-Null }

    $successCount = 0; $failCount = 0
    foreach ($prog in $escolha) {
        try {
            # Validação adicional para LocalDir
            $valido, $msg = Test-PastaValidaComPermissao $prog.LocalDir
            if (-not $valido) {
                Write-Log "Programa '$($prog.Nome)': LocalDir inválido - $msg" "ERROR"
                $failCount++
                continue
            }
            # Validação adicional para NuvemDir
            $valido, $msg = Test-PastaValidaComPermissao $prog.NuvemDir
            if (-not $valido) {
                Write-Log "Programa '$($prog.Nome)': NuvemDir inválido - $msg" "ERROR"
                $failCount++
                continue
            }

            $formattedDate = Get-Date -Format 'yyyy-MM-dd HH mm ss'
            $nomeBackup = "${prog.Nome} $formattedDate"
            $backupPath = Join-Path $backupExportDir $nomeBackup
            if (-not (Test-Path $backupPath)) { New-Item -ItemType Directory -Path $backupPath | Out-Null }

            Copy-Item -Path (Join-Path $prog.NuvemDir '*') -Destination $backupPath -Recurse -Force -ErrorAction SilentlyContinue
            Write-Log "Backup da pasta na nuvem copiado para: $backupPath" "INFO"

            # Compactar e apagar pasta de backup
            Compactar-PastaBackup -dirBackup $backupPath -nomePrograma $nomeBackup | Out-Null

            $cloudFolder = Ensure-SubfolderInCloudBase -cloudBase (Split-Path $prog.NuvemDir) -programName $prog.Nome
            robocopy $prog.LocalDir $cloudFolder /MIR /R:1 /W:1 | Out-Null
            Write-Log "Exportado: ${prog.Nome}" "INFO"
            $successCount++
        } catch {
            Write-Log "Erro exportando '${prog.Nome}': $_" "ERROR"
            $failCount++
        }
    }
    [System.Windows.Forms.MessageBox]::Show("Exportação concluída. Sucesso: $successCount. Falhas: $failCount.", "Resumo")
}

function Importar-Dados {
    [System.Windows.Forms.MessageBox]::Show("Dica: Use Ctrl + clique para selecionar múltiplos itens.", "Dica de Seleção")
    $mapeamentos = Carregar-MapeamentosComStatus
    $escolha = $mapeamentos | Out-GridView -Title "Importar (Nuvem → Local)" -OutputMode Multiple
    if (-not $escolha) {
        [System.Windows.Forms.MessageBox]::Show("Nenhum item selecionado para importação.", "Aviso")
        return
    }
    $lista = $escolha.Nome -join ", "
    $confirm = [System.Windows.Forms.MessageBox]::Show("Deseja realmente importar os dados para os programas: $lista ?", "Confirmação", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
    if ($confirm -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $backupImportDir = Join-Path $BackupDir "Backup-Importar-Dados"
    if (-not (Test-Path $backupImportDir)) { New-Item -ItemType Directory -Path $backupImportDir | Out-Null }

    $successCount = 0; $failCount = 0
    foreach ($prog in $escolha) {
        try {
            Write-Log "Processando importação para programa: $($prog.Nome)" "INFO"

            # Validação adicional para LocalDir
            $validoLocal, $msgLocal = Test-PastaValidaComPermissao $prog.LocalDir
            if (-not $validoLocal) {
                Write-Log "Programa '$($prog.Nome)': LocalDir inválido - $msgLocal" "ERROR"
                $failCount++
                continue
            }
            # Validação adicional para NuvemDir (pai)
            $cloudBaseDir = Split-Path $prog.NuvemDir
            $validoNuvem, $msgNuvem = Test-PastaValidaComPermissao $cloudBaseDir
            if (-not $validoNuvem) {
                Write-Log "Programa '$($prog.Nome)': NuvemDir inválido - $msgNuvem" "ERROR"
                $failCount++
                continue
            }

            $cloudFolder = Ensure-SubfolderInCloudBase -cloudBase $cloudBaseDir -programName $prog.Nome
            if (Test-Path $prog.LocalDir) {
                $formattedDate = Get-Date -Format 'yyyy-MM-dd HH mm ss'
                $nomeBackup = "${prog.Nome} $formattedDate"
                $backupPath = Join-Path $backupImportDir $nomeBackup
                if (Test-Path $backupPath) {
                    $oldBackup = "${backupPath}_old_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
                    Rename-Item -Path $backupPath -NewName $oldBackup -Force
                    Write-Log "Renomeado backup pré-existente para: $oldBackup" "INFO"
                }
                Move-Item -Path $prog.LocalDir -Destination $backupPath -Force -ErrorAction Stop
                Write-Log "Backup da pasta local movido para: $backupPath" "INFO"

                # Compactar pasta de backup local e apagar pasta original
                Compactar-PastaBackup -dirBackup $backupPath -nomePrograma $nomeBackup | Out-Null
            }
            else {
                Write-Log "Pasta local para backup não existe: $($prog.LocalDir)" "WARN"
            }
            robocopy $cloudFolder $prog.LocalDir /MIR /R:1 /W:1 | Out-Null
            Write-Log "Dados importados da nuvem para local: $($prog.Nome)" "INFO"
            $successCount++
        }
        catch {
            Write-Log "Erro na importação/backup para '${prog.Nome}': $_" "ERROR"
            [System.Windows.Forms.MessageBox]::Show("Erro durante backup/importação do programa $($prog.Nome): `n$_","Erro")
            $failCount++
        }
    }
    [System.Windows.Forms.MessageBox]::Show("Importação concluída. Sucesso: $successCount. Falhas: $failCount.", "Resumo")
}

function Criar-Link {
    [System.Windows.Forms.MessageBox]::Show("Dica: Use Ctrl + clique para selecionar múltiplos itens.", "Dica de Seleção")
    $mapeamentos = Carregar-MapeamentosComStatus
    $escolha = $mapeamentos | Out-GridView -Title "Criar link (Local → Nuvem)" -OutputMode Multiple
    if (-not $escolha) {
        [System.Windows.Forms.MessageBox]::Show("Nenhum item selecionado para criar link.", "Aviso")
        return
    }
    foreach ($prog in $escolha) {
        try {
            $cloudFolder = $prog.NuvemDir
            $cloudFolderExists = Test-Path $cloudFolder
            $cloudFolderNotEmpty = $false
            if ($cloudFolderExists) {
                $cloudFolderNotEmpty = (Get-ChildItem -Path $cloudFolder -File -Recurse -ErrorAction SilentlyContinue).Count -gt 0
            }
            if (-not $cloudFolderExists -or -not $cloudFolderNotEmpty) {
                $msg = "A pasta do programa na nuvem está vazia ou não existe.`nRecomenda-se exportar os dados antes de criar o link para evitar perda.`nDeseja continuar mesmo assim?"
                $resposta = [System.Windows.Forms.MessageBox]::Show($msg, "Aviso de Exportação", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
                if ($resposta -ne [System.Windows.Forms.DialogResult]::Yes) {
                    Write-Log "Criação de link para ${prog.Nome} cancelada pelo usuário devido a pasta na nuvem vazia" "WARN"
                    continue
                }
            }
            if (Test-Path $prog.LocalDir) {
                $dataHora = Get-Date -Format 'yyyyMMdd_HHmmss'
                $nomePasta = Split-Path $prog.LocalDir -Leaf
                $backupNome = "Backup_${nomePasta}_$dataHora"
                $backupDestino = Join-Path $BackupDir $backupNome
                Move-Item $prog.LocalDir $backupDestino -Force
                Write-Log "Backup da pasta local para: $backupDestino" "INFO"
            }
            New-Item -ItemType SymbolicLink -Path $prog.LocalDir -Target $prog.NuvemDir | Out-Null
            Write-Log "Link criado: ${prog.LocalDir} -> ${prog.NuvemDir}" "INFO"
        } catch {
            Write-Log "Erro criando link ${prog.LocalDir} -> ${prog.NuvemDir}: $_" "ERROR"
        }
    }
    [System.Windows.Forms.MessageBox]::Show("Links criados com sucesso.", "Confirmação")
}

function Configurar-BackupDir {
    $novoBackupDir = Select-FolderDialog "Selecione o diretório base para backups"
    if ($novoBackupDir) {
        $backupFinal = Join-Path $novoBackupDir "Backup"
        if (-not (Test-Path $backupFinal)) {
            New-Item -ItemType Directory -Path $backupFinal | Out-Null
        }
        Save-BackupDir -path $backupFinal
        [System.Windows.Forms.MessageBox]::Show("Diretório de backup alterado para:`n$backupFinal","Configuração")
    }
}

do {
    $opcoes = @(
        [PSCustomObject]@{Opção="Adicionar novo mapeamento"},
        [PSCustomObject]@{Opção="Editar mapeamento"},
        [PSCustomObject]@{Opção="Apagar mapeamento"},
        [PSCustomObject]@{Opção="Exportar dados (Local → Nuvem)"},
        [PSCustomObject]@{Opção="Importar dados (Nuvem → Local)"},
        [PSCustomObject]@{Opção="Criar link (Local → Nuvem)"},
        [PSCustomObject]@{Opção="Configurar diretório de backups"},
        [PSCustomObject]@{Opção="Visualizar logs"}
    ) | Out-GridView -Title "Gerenciador de Programas x Nuvem - Portátil" -OutputMode Single

    if (-not $opcoes) { break }

    switch ($opcoes.Opção) {
        "Adicionar novo mapeamento"        { Add-Mapeamento }
        "Editar mapeamento"                { Edit-Mapeamento }
        "Apagar mapeamento"                { Remove-Mapeamento }
        "Exportar dados (Local → Nuvem)"   { Exportar-Dados }
        "Importar dados (Nuvem → Local)"   { Importar-Dados }
        "Criar link (Local → Nuvem)"       { Criar-Link }
        "Configurar diretório de backups"  { Configurar-BackupDir }
        "Visualizar logs"                  { Show-LogViewer }
    }
} while ($true)
