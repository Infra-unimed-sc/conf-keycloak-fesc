# <NOME_DO_KUSTOMIZE_CONFIG_REPO_DIR>: Configurações Kubernetes da Aplicação <NOME_DA_APP_CURTO>

Este repositório contém os manifestos Kustomize que definem a configuração Kubernetes para a aplicação
**<NOME_DA_APP_CURTO>**. Ele é a fonte da verdade para a implantação, atualização e gerenciamento dos recursos da
aplicação no ambiente OKE.

---

## Detalhes da Aplicação (COMPLETE AQUI!)

*   **Nome Completo da Aplicação:** [Ex: Sistema de Gestão de Clientes ContosoApp]
*   **Descrição:** [Descreva brevemente a funcionalidade da aplicação.]
*   **Time Responsável:** [Indique a equipe ou squads responsáveis.]
*   **Tecnologias Principais:** [Ex: Spring Boot, Node.js, Go, Python]
*   **Configuração de Portas:** Por padrão, o Service expõe a porta 8080 e o container escuta na 80. Para customizar,
    consulte a seção "Configurações Específicas".
*   **Caminho para logs (se relevante):** [Ex: /var/log/<NOME_DA_APP_CURTO>.log]

---

## Estrutura do Repositório

A estrutura é organizada para gerenciar as configurações da aplicação, definindo variações por ambiente (DEV, HML, PRD)
e integrando-se à base de configurações corporativa (=REPO-CONF-BASE=).

```
<NOME_DO_KUSTOMIZE_CONFIG_REPO_DIR>/
├── kustomize/                   # Contém os overlays e recursos locais da aplicação.
│   ├── base/                    # Aponta para a base remota e ativa recursos locais opcionais.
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
├── README.md                    # Este arquivo.
├── README-INSTRUCTIONS.md       # Instruções de como usar o template (o README.md original).
├── variaveis_template.csv       # Arquivo de variáveis para configuração inicial.
└── transforma_template.sh       # Script de transformação para configuração inicial.
```

---

## Como Gerar e Validar os Manifestos

Os manifestos são gerados a partir dos overlays Kustomize (=kustomize/overlays/{dev,hml,prd}=). Para validar localmente:
```bash
# Gere e inspecione o manifesto de um ambiente específico.
kubectl kustomize kustomize/overlays/dev # ou hml, prd
```

---

## Configurações Específicas e Personalizações

A configuração inicial é centralizada no arquivo =variaveis_template.csv=. O script =transforma_template.sh= aplica as
configurações e gerencia a ativação de recursos e patches de forma inteligente e condicional.

*   **Valores Definidos no Onboarding (=variaveis_template.csv=):**
    O script aplica substituições com precisão, definindo o =namePrefix=, ajustando =labels= e =seletores=, e injetando
    valores literais (como FQDNs e portas) diretamente nos patches dos overlays.

*   **Lógica Condicional Automatizada:**

    *   **Rede (Service e Portas):**
        *   **Padrão:** A aplicação usa o Service padrão do =REPO-CONF-BASE= (porta =8080=, targetPort =80=).
        *   **Customização:** Para usar portas customizadas, é **obrigatório** o preenchimento de **ambos** os campos
      ={{ONBOARD_SERVICE_EXPOSED_PORT}}= e ={{ONBOARD_CONTAINER_LISTEN_PORT}}= no =variaveis_template.csv=.
        *   **Ação do Script:** Se a condição de customização for atendida, o script ativará e configurará, em cada
      overlay, os patches =*-service-port-patch.yaml= e =*-deployment-container-port-patch.yaml=.

    *   **Storage (PV/PVC):**
        *   **Condição:** Preenchimento de qualquer uma das variáveis de storage no CSV (={{FSS_VOLUME_HANDLE_PLACEHOLDER}}=,
          ={{NFS_PATH_PLACEHOLDER}}=, ou ={{NFS_SERVER_PLACEHOLDER}}=).
        *   **Ação do Script:** Ativa automaticamente os recursos =pv.yaml= e =pvc.yaml= no =kustomize/base/kustomization.yaml=
          descomentando as linhas correspondentes e preenche seus respectivos placeholders.

    *   **Recursos do Container (CPU/Memória):**
        *   **Condição:** Preenchimento de ={{ONBOARD_APP_MEMORY_REQUEST}}= ou ={{ONBOARD_APP_CPU_REQUEST}}= no CSV.
        *   **Ação do Script:** Ativa e preenche automaticamente o patch de recursos do Deployment
          (=...-deployment-resources-patch.yaml=) nos overlays correspondentes.

    *   **Segredos (ExternalSecret):**
        *   **Condição de Ativação (Opt-in):** Para habilitar a integração com o OCI Vault, é **obrigatório** o
          preenchimento de **todas as três variáveis** de chave do Vault no =variaveis_template.csv=:
          ={{ONBOARD_VAULT_SECRET_KEY_DEV}}=, ={{ONBOARD_VAULT_SECRET_KEY_HML}}= e ={{ONBOARD_VAULT_SECRET_KEY_PRD}}=.
        *   **Ação do Script (se ativado):** Se a condição for atendida, o script ativa o patch
          =*-deployment-secret-env-patch.yaml= em cada overlay, garantindo que o Deployment consuma a Secret criada
          pelo ExternalSecret.
        *   **Ação Manual Requerida (Se Desativado):** Se você optar por *não* utilizar esta funcionalidade (deixando as
          chaves do Vault em branco), será necessário editar manualmente cada arquivo =bootstrap-{dev,hml,prd}.yaml=
          após a execução do script e remover o segundo documento YAML (a seção que define o =ExternalSecret= de nome
          =<NOME_DA_APP_CURTO>-secret=).

*   **Variáveis de Ambiente (ConfigMap):**
    As variáveis de ambiente da aplicação são definidas no =configMapGenerator= dentro de =kustomize/base/kustomization.yaml=.
    O =Deployment= da aplicação é automaticamente configurado para consumir este ConfigMap.

---

## Integração com a Esteira CI/CD (OCI DevOps)

Este repositório (=<NOME_DO_KUSTOMIZE_CONFIG_REPO_DIR>=) é utilizado pela pipeline de CI/CD. Ele e o =REPO-CONF-BASE=
são clonados como **diretórios irmãos** do repositório de código-fonte. A lógica de geração de manifestos está no
=build_spec.yaml= do código-fonte, que usa =kustomize build= e =yq= para aplicar overrides da pipeline.

---

## Outras Ações e Considerações

*   **Criação de Namespaces:** Os manifestos =bootstrap-*.yaml= podem ser aplicados para criar as namespaces e os
    ExternalSecrets necessários.
*   **Secret para ImagePull (=regcred=):** Criado automaticamente pelo ExternalSecret definido no arquivo de bootstrap.
*   **Dúvidas/Suporte:** Para suporte relacionado à infraestrutura Kubernetes e pipelines, contate a equipe de
    Plataforma/Infraestrutura.

Para instruções sobre como *configurar* uma nova aplicação a partir do template, consulte =README-INSTRUCTIONS.MD=.
