# REPO-CONF-TEMPLATE: Guia de Onboarding para Novas Aplicações Kubernetes

Este repositório serve como um *template genérico e padronizado* para a criação e gerenciamento de manifestos Kubernetes
(K8s) para novas aplicações. Utiliza o *Kustomize* para definir uma base comum de recursos (via =REPO-CONF-BASE= remoto) e
aplica variações específicas por ambiente através de overlays e patches.

**Objetivo:** Agilizar e padronizar o processo de "onboarding" de novas aplicações ao OKE, garantindo consistência,
reuso de código e aplicação de boas práticas.

---

## Estrutura do Repositório (REPO-CONF-TEMPLATE)

A estrutura é organizada para facilitar a criação de novos repositórios de configuração de aplicações:

```
REPO-CONF-TEMPLATE/
├── kustomize/                   # Contém os overlays e recursos locais da aplicação.
│   ├── base/                    # Contém recursos locais ativados condicionalmente e aponta para a base remota.
│   │   ├── kustomization.yaml   # Gerencia recursos locais (PV/PVC) e aponta para a base remota.
│   │   ├── patches
│   │   │   ├── deployment-configmap-patch.yaml #Contém a lógica para variáveis 
│   │   │   └── deployment-mount.yaml # Contém as configuracoes para os pontos de montagem
│   │   ├── pvc.yaml             # Template de PersistentVolumeClaim, ativado condicionalmente.
│   │   └── pv.yaml              # Template de PersistentVolume, ativado condicionalmente.
│   └── overlays/
│       ├── dev/                 # Overlay para ambiente de Desenvolvimento.
│       │   ├── kustomization.yaml
│       │   └── patches/
│       ├── hml/                 # Overlay para ambiente de Homologação.
│       └── prd/                 # Overlay para ambiente de Produção.
├── bootstrap-dev.yaml           # Manifesto de bootstrapping para DEV (Namespace, ExternalSecrets).
├── bootstrap-hml.yaml           # Manifesto de bootstrapping para HML.
├── bootstrap-prd.yaml           # Manifesto de bootstrapping para PRD.
├── build_spec.yaml              # Modelo do build_spec.yaml para o repositório de CÓDIGO-FONTE da APP.
├── README.md                    # O README da sua aplicação (gerado do README-TEMPL.md).
├── README-INSTRUCTIONS.md       # Este arquivo! Contém as instruções para usar o template.
├── variaveis_template.csv       # Arquivo de variáveis do template para substituição automatizada.
└── transforma_template.sh       # Script para executar a substituição das variáveis do template.
```

---

## Fluxo de Utilização: Publicando uma Nova Aplicação

### 1. Clonar e Inicializar o Repositório da Aplicação

1.  *Clonar este repositório template:*
    ```bash
    git clone <URL_DESTE_REPO_TEMPLATE> CONF-APP-NOME-K8S
    cd CONF-APP-NOME-K8S
    ```
2.  *Inicializar um novo histórico Git (recomendado):*
    ```bash
    rm -rf .git
    git init && git add . && git commit -m "Commit inicial do template para a nova aplicação"
    ```
3.  *Configurar o novo repositório remoto e fazer o primeiro push.*

### 2. Edição e Transformação Local dos Arquivos

A maioria das personalizações será feita através do arquivo =variaveis_template.csv= e executando o script
=transforma_template.sh= localmente.

1.  *Preencher as Variáveis em =variaveis_template.csv=:*
    *   Abra o arquivo e preencha a coluna =PARA= com os valores específicos da nova aplicação.
    *   **Importante:** Este arquivo usa =;= (ponto e vírgula) como delimitador.
    *   **Campos Essenciais:** Variáveis como =app-template=, =iam-shared-services-fesc-dev=, etc., são obrigatórias e o script
        validará seu preenchimento.
    *   **Campos Condicionais e a Regra "Tudo ou Nada":**
        *   **Portas Customizadas:** Para usar portas customizadas, é **obrigatório** preencher *ambos* os campos
          ={{ONBOARD_SERVICE_EXPOSED_PORT}}= e ={{ONBOARD_CONTAINER_LISTEN_PORT}}=.
        *   **Segredos (ExternalSecret):** Para habilitar a integração com o OCI Vault, é **obrigatório** o preenchimento
          de *todas as três variáveis* de chave do Vault: ={{ONBOARD_VAULT_SECRET_KEY_DEV}}=,
          ={{ONBOARD_VAULT_SECRET_KEY_HML}}= e ={{ONBOARD_VAULT_SECRET_KEY_PRD}}=.
        *   **Validação do Script:** O script =transforma_template.sh= impõe uma validação rigorosa para essas
          condições. Se a regra "Tudo ou Nada" não for atendida, o script **abortará a execução** sem aplicar nenhuma
          alteração, garantindo que a funcionalidade seja ativada corretamente ou não seja ativada de forma parcial.

2.  *Executar o Script de Transformação =transforma_template.sh=:*
    *   Após preencher o CSV, execute o script na raiz do repositório:
        ```bash
        ./transforma_template.sh
        ```
    *   Este script aplica as substituições com precisão e gerencia a ativação condicional de recursos e patches.
    *   **Revise as alterações:** Sempre execute =git diff= após rodar o script para verificar se as substituições ocorreram
        conforme o esperado.

### 3. Ajustes Manuais Adicionais (Se Necessário)

Após a execução do script, a maioria das configurações estará pronta. Ajustes manuais podem ser necessários para:

-   =kustomize/base/pv.yaml=: Se o storage foi ativado, é necessário descomentar a seção de volume correta (=csi= ou =nfs=)
    e remover a outra. O script preenche os placeholders, mas não
    escolhe o tipo de volume.
-  =kustomize/base/patches/deployment-mount.yaml=: Deve ser editado
   para a ativação de pontos de montagem efêmeros e também para
   qualquer volume persistente adicional.
-   =kustomize/base/kustomization.yaml=: Para adicionar variáveis de ambiente no =configMapGenerator=.
-   **=bootstrap-*.yaml= (Ajuste Condicional CRÍTICO):**
    *   **AÇÃO MANUAL OBRIGATÓRIA:** Se a sua aplicação **não** for utilizar a integração com o OCI Vault (ou seja, você
      deixou as variáveis ={{ONBOARD_VAULT_SECRET_KEY...}}= em branco no CSV), você **deve** editar manualmente cada
      arquivo =bootstrap-{dev,hml,prd}.yaml= após a execução do script.
    *   **O que fazer:** Em cada um desses arquivos, remova completamente o segundo documento YAML — a seção inteira que
      define o =ExternalSecret= de nome =app-template-secret=. A falha em remover esta seção resultará em um erro de
      deploy.

### 4. Integração com Plataformas de CI/CD (OCI DevOps)

-   =build_spec.yaml=: Este arquivo na raiz do template é um modelo. Ele deve ser *copiado e adaptado para o repositório
    de código-fonte* da aplicação. A lógica de overrides com =yq= garante a flexibilidade da pipeline.

---

## Arquivos que Podem Exigir Atenção Manual

-   =variaveis_template.csv=: O ponto de entrada para toda a configuração.
-   =kustomize/base/kustomization.yaml=: Para adicionar variáveis de ambiente no =configMapGenerator=.
-   =kustomize/base/pv.yaml=: Para selecionar o tipo de storage (=csi= ou =nfs=).
-   **=bootstrap-*.yaml=**: Para remover a seção de secret da aplicação, caso não seja utilizada.

O script =transforma_template.sh= cuidará da ativação e configuração da maioria dos arquivos, incluindo os patches nos
overlays, e os recursos de PV/PVC e ExternalSecret.

---

## Outras Ações e Considerações

*   **Criação de Namespaces:** Devem ser criadas manualmente no cluster OKE antes do deploy inicial, ou aplicando os
    arquivos =bootstrap-*.yaml= gerados.
*   **Secret para ImagePull (=regcred=):** Será criado pelo ExternalSecret definido no arquivo de bootstrap.
*   **Validação Local:** Antes de fazer o push, sempre valide a saída do Kustomize:
    ```bash
    kubectl kustomize kustomize/overlays/dev # ou hml, prd
    ```
