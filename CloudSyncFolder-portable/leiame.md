# Gerenciador de Programas x Nuvem - Versão Portátil

## Descrição

Este script PowerShell portátil gerencia a sincronização de dados entre pastas locais e uma nuvem simulada através de uma estrutura local, facilitando backups, importação, exportação e criação de links simbólicos. Foi desenvolvido para ser facilmente transportável, funcionando corretamente ao ser movido entre diretórios ou executado como um arquivo EXE gerado via PS2EXE.

## Funcionalidades

- Adição, edição e remoção de mapeamentos entre pastas locais e pastas na nuvem simulada.
- Exportação de dados (sincronização do local para a nuvem).
- Importação de dados (sincronização da nuvem para o local).
- Criação de links simbólicos entre pastas para otimizar uso de espaço na nuvem.
- Backup automático das pastas locais e na nuvem antes de operações importantes.
- Interface gráfica simples via Out-GridView e MessageBox para seleção e feedback.
- Armazenamento das configurações e dados na própria pasta do script, garantindo portabilidade.
- Correção para execução como EXE standalone, garantindo detecção correta dos caminhos base.

## Como Usar

1. Coloque a pasta do script em um local desejado (pode ser um diretório na nuvem ou local).

2. Execute o script PowerShell (.ps1) ou o executável (.exe) gerado via PS2EXE.

3. Use o menu para gerenciar as operações disponíveis:

    - **Adicionar novo mapeamento:** Escolha uma pasta local e defina o nome do programa; a pasta correspondente na nuvem será criada automaticamente na pasta `Dados` ao lado do script.
    
    - **Editar mapeamento:** Altere nome ou caminhos dos mapeamentos existentes.
    
    - **Apagar mapeamento:** Remova mapeamentos indesejados.
    
    - **Exportar dados (Local → Nuvem):** Faça backup da nuvem e sincronize os dados locais para a nuvem.
    
    - **Importar dados (Nuvem → Local):** Faça backup local e sincronize dados da nuvem para o local.
    
    - **Criar link (Local → Nuvem):** Substitua a pasta local por link simbólico apontando para a nuvem.
    
    - **Configurar diretório de backups:** Modifique o local onde os backups são armazenados.

4. Feche a janela do programa para sair.

## Dicas e Cuidados

- Sempre mantenha um backup dos seus dados antes de realizar operações importantes.

- Mantenha a estrutura da pasta do script intacta, especialmente as pastas `Dados` (armazenamento na nuvem) e `Backups`.

- Se executar como .exe, certifique-se de executar com permissões suficientes para criar links simbólicos e acessar arquivos.

- Para editar o script, modifique o arquivo `.ps1` original e compile novamente para `.exe` com PS2EXE.

- O script exige PowerShell compatível e permissões no sistema para operações com arquivos e diretórios.

## Requisitos

- Windows com PowerShell (versão 5.1 ou superior recomendada).

- Para uso do `.exe`, nenhuma instalação adicional necessária além de permissões adequadas.

- Para uso direto do `.ps1`, permissões para executar scripts devem estar habilitadas (exemplo: `Set-ExecutionPolicy RemoteSigned`).

- Ferramenta PS2EXE para compilar script, se desejar a versão executável.

## Como compilar para EXE

Instale o módulo PS2EXE:

Install-Module -Name ps2exe -Scope CurrentUser
Import-Module ps2exe
Invoke-PS2EXE -InputFile "seu_script.ps1" -OutputFile "seu_script.exe"

text

## Contato e Suporte

Para dúvidas, sugestões ou contribuições, entre em contato com o autor, o Chat GPT e Perplexity, poque eu não sei de nada.

---

