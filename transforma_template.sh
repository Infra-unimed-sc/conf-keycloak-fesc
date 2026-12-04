#!/bin/bash
# transforma_template.sh (v0.19 - The assembler)
#
# Automatiza a substituição de variáveis para o onboarding de uma nova APP.
# O script valida todas as entradas críticas antes de iniciar as transformações,
# prevenindo um estado de execução parcial. A customização é gerenciada via
# ativação condicional de patches e pela geração de arquivos de bootstrapping.

echo "Iniciando a transformação do template Kustomize (v0.19 - The assembler)..."

# --- Validação de Pré-requisitos de Arquivo ---
if [ ! -f "variaveis_template.csv" ]; then
    echo "ERRO: Arquivo 'variaveis_template.csv' não encontrado."
    exit 1
fi

# --- Carga e Validação de Variáveis ---
echo "Lendo e validando variáveis de 'variaveis_template.csv'..."

# Lê todas as variáveis do CSV para um array associativo, ignorando a primeira linha
declare -A VARS
while IFS=';' read -r DE PARA DESCRICAO; do
    DE_TRIMMED=$(echo "$DE" | xargs)
    PARA_TRIMMED=$(echo "$PARA" | xargs)
    if [ -n "$PARA_TRIMMED" ]; then
        VARS["$DE_TRIMMED"]="$PARA_TRIMMED"
    fi
done < <(tail -n +2 "variaveis_template.csv")

# --- BLOCO DE VALIDAÇÃO CENTRALIZADO (GUARDRAILS) ---
# Todas as validações que podem interromper o script ocorrem aqui,
# ANTES de qualquer transformação de arquivo.

# Guardrail 1: Validação de campos essenciais do CSV
ESSENTIAL_VARS=(
    "app-template"
    "iam-shared-services-fesc-dev"
    "iam-shared-services-fesc-hml"
    "iam-shared-services-fesc-prd"
    "sa-saopaulo-1.ocir.io/unimedcloud/"
    "{{ONBOARD_VAULT_REGCRED_SECRET_KEY}}"
)
for VAR_NAME in "${ESSENTIAL_VARS[@]}"; do
    if [ -z "${VARS[$VAR_NAME]}" ]; then
        echo "ERRO DE VALIDAÇÃO: A variável essencial '${VAR_NAME}' não foi preenchida."
        echo "O script não pode continuar sem aplicar alterações."
        exit 1
    fi
done

# Guardrail 2: Validação de consistência para portas customizadas
SERVICE_PORT="${VARS['{{ONBOARD_SERVICE_EXPOSED_PORT}}']}"
CONTAINER_PORT="${VARS['{{ONBOARD_CONTAINER_LISTEN_PORT}}']}"

if [ -n "$SERVICE_PORT" ] && [ -z "$CONTAINER_PORT" ]; then
    echo "ERRO DE VALIDAÇÃO: A porta do serviço foi preenchida, mas a porta do container não."
    echo "Para customização, AMBAS as variáveis de porta devem ser preenchidas."
    exit 1
elif [ -z "$SERVICE_PORT" ] && [ -n "$CONTAINER_PORT" ]; then
    echo "ERRO DE VALIDAÇÃO: A porta do container foi preenchida, mas a porta do serviço não."
    echo "Para customização, AMBAS as variáveis de porta devem ser preenchidas."
    exit 1
fi

# Guardrail 3: Validação de consistência para ExternalSecret da aplicação ("Tudo ou Nada")
SECRET_KEY_DEV="${VARS['{{ONBOARD_VAULT_SECRET_KEY_DEV}}']}"
SECRET_KEY_HML="${VARS['{{ONBOARD_VAULT_SECRET_KEY_HML}}']}"
SECRET_KEY_PRD="${VARS['{{ONBOARD_VAULT_SECRET_KEY_PRD}}']}"

APP_SECRETS_ENABLED=false
if [ -n "$SECRET_KEY_DEV" ] || [ -n "$SECRET_KEY_HML" ] || [ -n "$SECRET_KEY_PRD" ]; then
    echo "Intenção de uso do ExternalSecret da aplicação detectada. Validando consistência..."
    if [ -z "$SECRET_KEY_DEV" ] || [ -z "$SECRET_KEY_HML" ] || [ -z "$SECRET_KEY_PRD" ]; then
        echo "ERRO DE VALIDAÇÃO: O uso do ExternalSecret foi detectado, mas a configuração está incompleta."
        echo "Para ativar esta funcionalidade, TODAS as três variáveis (DEV, HML, PRD) de chave do Vault devem ser preenchidas."
        echo "O script será encerrado sem aplicar alterações."
        exit 1
    fi
    APP_SECRETS_ENABLED=true
else
    echo "Nenhuma chave de Secret do Vault para a aplicação preenchida. A funcionalidade não será ativada."
fi
# --- FIM DO BLOCO DE VALIDAÇÃO CENTRALIZADO ---

echo "Validação concluída com sucesso. Iniciando transformações..."

# --- 1. Preparação e Execução das Transformações ---

APP_TEMPLATE_PLACEHOLDER="app-template"
APP_SHORT_NAME="${VARS[$APP_TEMPLATE_PLACEHOLDER]}"
APP_SECRET_FINAL_NAME="${APP_SHORT_NAME}-secret"

echo "Aplicando transformações para a aplicação: ${APP_SHORT_NAME}..."

# 1a. Substituições ESPECÍFICAS para o nome curto da aplicação
echo "  - Substituindo namePrefix, labels e referências de nome da aplicação..."
sed -i "s|namePrefix: ${APP_TEMPLATE_PLACEHOLDER}-|namePrefix: ${APP_SHORT_NAME}-|g" kustomize/overlays/*/kustomization.yaml
find . -type f -name "*.yaml" -exec sed -i "s|\([[:space:]]\+app:\s\+\)${APP_TEMPLATE_PLACEHOLDER}|\1${APP_SHORT_NAME}|g" {} +
find kustomize/overlays/*/patches/ -type f -name "*-deployment-image-patch.yaml" -exec sed -i "s|/${APP_TEMPLATE_PLACEHOLDER}:|/${APP_SHORT_NAME}:|g" {} +
sed -i "s|<NOME_DA_APP_CURTO>|${APP_SHORT_NAME}|g" README-TEMPL.md
sed -i "s|name: ${APP_TEMPLATE_PLACEHOLDER}-image|name: ${APP_SHORT_NAME}-image|g" build_spec.yaml
sed -i "s|name: ${APP_TEMPLATE_PLACEHOLDER}-manifest|name: ${APP_SHORT_NAME}-manifest|g" build_spec.yaml
sed -i "s|APP_SHORT_NAME: \"${APP_TEMPLATE_PLACEHOLDER}\"|APP_SHORT_NAME: \"${APP_SHORT_NAME}\"|g" build_spec.yaml

# 1b. Substituições GENÉRICAS para outras variáveis (excluindo aquelas tratadas especificamente)
echo "  - Aplicando substituições para outras variáveis do CSV..."
for DE_VAR in "${!VARS[@]}"; do
    # Variáveis tratadas em blocos lógicos dedicados são ignoradas aqui.
    case "$DE_VAR" in
        "${APP_TEMPLATE_PLACEHOLDER}" | "{{ONBOARD_SERVICE_EXPOSED_PORT}}" | "{{ONBOARD_CONTAINER_LISTEN_PORT}}" | \
        "{{ONBOARD_VAULT_SECRET_KEY_DEV}}" | "{{ONBOARD_VAULT_SECRET_KEY_HML}}" | "{{ONBOARD_VAULT_SECRET_KEY_PRD}}" | \
        "{{ONBOARD_VAULT_REGCRED_SECRET_KEY}}" | \
        "{{FSS_VOLUME_HANDLE_PLACEHOLDER}}" | "{{NFS_PATH_PLACEHOLDER}}" | "{{NFS_SERVER_PLACEHOLDER}}" | \
        "{{ONBOARD_APP_MEMORY_REQUEST}}" | "{{ONBOARD_APP_CPU_REQUEST}}" | "10Gi")
            continue
            ;;
        *)
            PARA_VAR="${VARS[$DE_VAR]}"
            find . -type f \( -name "*.yaml" -o -name "*.md" -o -name "*.sh" \) -exec sed -i "s|${DE_VAR}|${PARA_VAR}|g" {} +
            ;;
    esac
done

# 1c. Tratamento Específico de Placeholders no Ambiente
echo "  - Resolvendo placeholders de ambiente e segredos nos arquivos."

# Substituição do nome final da Secret da aplicação nos patches de Deployment
find kustomize/overlays/*/patches/ -type f -name "*-deployment-secret-env-patch.yaml" -exec sed -i "s|{{APP_SECRET_NAME_IN_DEPLOYMENT}}|${APP_SECRET_FINAL_NAME}|g" {} +

# Tratamento Específico para a Porta do Ingress
PORTA_INGRESS_FINAL="${VARS['{{ONBOARD_SERVICE_EXPOSED_PORT}}']:-8080}"
for OVERLAY_DIR in kustomize/overlays/*/; do
    ENV_NAME=$(basename "$OVERLAY_DIR")
    INGRESS_PATCH_FILE="${OVERLAY_DIR}/patches/${ENV_NAME}-ingress-patch.yaml"

    if [ -f "$INGRESS_PATCH_FILE" ]; then
        sed -i "s|{{ONBOARD_SERVICE_EXPOSED_PORT}}|${PORTA_INGRESS_FINAL}|g" "$INGRESS_PATCH_FILE"
    fi
done

# 1d. Gerenciamento Condicional dos Patches Opcionais (Portas, Recursos, Segredos)
echo "  - Gerenciando patches opcionais para portas, recursos e segredos..."
APP_MEMORY_REQUEST="${VARS['{{ONBOARD_APP_MEMORY_REQUEST}}']}"
APP_CPU_REQUEST="${VARS['{{ONBOARD_APP_CPU_REQUEST}}']}"

for OVERLAY_DIR in kustomize/overlays/*/; do
    ENV_NAME=$(basename "$OVERLAY_DIR")
    KUSTOMIZATION_FILE="${OVERLAY_DIR}/kustomization.yaml"
    PATCHES_DIR="${OVERLAY_DIR}/patches"

    # --- Lógica de Sincronização de Portas ---
    if [ -n "$SERVICE_PORT" ] && [ -n "$CONTAINER_PORT" ]; then
        echo "    - Ativando e preenchendo patches de portas para ${ENV_NAME}."
        sed -i "s|{{ONBOARD_SERVICE_EXPOSED_PORT}}|${SERVICE_PORT}|g" "${PATCHES_DIR}/${ENV_NAME}-service-port-patch.yaml"
        sed -i "s|{{ONBOARD_CONTAINER_LISTEN_PORT}}|${CONTAINER_PORT}|g" "${PATCHES_DIR}/${ENV_NAME}-service-port-patch.yaml"
        grep -qF "path: patches/${ENV_NAME}-service-port-patch.yaml" "$KUSTOMIZATION_FILE" || \
            sed -i "/patches:/a \ \ - path: patches/${ENV_NAME}-service-port-patch.yaml\n    target:\n      kind: Service\n      name: base-service" "$KUSTOMIZATION_FILE"
        
        sed -i "s|{{ONBOARD_CONTAINER_LISTEN_PORT}}|${CONTAINER_PORT}|g" "${PATCHES_DIR}/${ENV_NAME}-deployment-container-port-patch.yaml"
        grep -qF "path: patches/${ENV_NAME}-deployment-container-port-patch.yaml" "$KUSTOMIZATION_FILE" || \
            sed -i "/patches:/a \ \ - path: patches/${ENV_NAME}-deployment-container-port-patch.yaml\n    target:\n      kind: Deployment\n      name: base-deployment" "$KUSTOMIZATION_FILE"
    fi

    # --- Lógica para Recursos (CPU/Memória) ---
    if [ -n "$APP_MEMORY_REQUEST" ] || [ -n "$APP_CPU_REQUEST" ]; then
        echo "    - Ativando e preenchendo patch de recursos para ${ENV_NAME}."
        sed -i "s|{{ONBOARD_APP_MEMORY_REQUEST}}|${APP_MEMORY_REQUEST:-}|g" "${PATCHES_DIR}/${ENV_NAME}-deployment-resources-patch.yaml"
        sed -i "s|{{ONBOARD_APP_CPU_REQUEST}}|${APP_CPU_REQUEST:-}|g" "${PATCHES_DIR}/${ENV_NAME}-deployment-resources-patch.yaml"
        grep -qF "path: patches/${ENV_NAME}-deployment-resources-patch.yaml" "$KUSTOMIZATION_FILE" || \
            sed -i "/patches:/a \ \ - path: patches/${ENV_NAME}-deployment-resources-patch.yaml\n    target:\n      kind: Deployment\n      name: base-deployment" "$KUSTOMIZATION_FILE"
    fi

    # --- Lógica para Segredos da Aplicação ---
    if [ "$APP_SECRETS_ENABLED" = true ]; then
        echo "    - Ativando patch para injetar a Secret da aplicação no Deployment de ${ENV_NAME}."
        grep -qF "path: patches/${ENV_NAME}-deployment-secret-env-patch.yaml" "$KUSTOMIZATION_FILE" || \
            sed -i "/patches:/a \ \ - path: patches/${ENV_NAME}-deployment-secret-env-patch.yaml\n    target:\n      kind: Deployment\n      name: base-deployment" "$KUSTOMIZATION_FILE"
    fi
done

# 1e. Lógica Condicional para PV/PVC (Storage)
echo "  - Verificando configuração de PV/PVC..."
KUSTOMIZE_BASE_FILE="kustomize/base/kustomization.yaml"
FSS_HANDLE="${VARS['{{FSS_VOLUME_HANDLE_PLACEHOLDER}}']}"
NFS_PATH="${VARS['{{NFS_PATH_PLACEHOLDER}}']}"
NFS_SERVER="${VARS['{{NFS_SERVER_PLACEHOLDER}}']}"
MOUNT_PATH="${VARS['{{MOUNT_PATH}}']}"
PVC_SIZE="${VARS['10Gi']:-10Gi}" # Usar 10Gi como default se não preenchido

if [ -n "$FSS_HANDLE" ] || [ -n "$NFS_PATH" ] || [ -n "$NFS_SERVER" ]; then
    echo "    - Variáveis de storage detectadas. Ativando e preenchendo PV/PVC na base local."
    # Preenche os placeholders no pv.yaml e pvc.yaml
    sed -i "s|{{FSS_VOLUME_HANDLE_PLACEHOLDER}}|${FSS_HANDLE}|g" kustomize/base/pv.yaml
    sed -i "s|{{NFS_PATH_PLACEHOLDER}}|${NFS_PATH}|g" kustomize/base/pv.yaml
    sed -i "s|{{NFS_SERVER_PLACEHOLDER}}|${NFS_SERVER}|g" kustomize/base/pv.yaml
    sed -i "s|10Gi|${PVC_SIZE}|g" kustomize/base/pvc.yaml
    # Substitui o placeholder do ponto de montagem no Patch especifico
    sed -i "s|{{MOUNT_PATH}}|${MOUNT_PATH}|g" kustomize/base/patches/deployment-mount.yaml
    # Descomentar as linhas se estiverem comentadas
    sed -i '15,16s/^#//' "$KUSTOMIZE_BASE_FILE"
    sed -i '24,27s/^#//' "$KUSTOMIZE_BASE_FILE"
    echo "    - Pontos de montagem ativados. ATENÇÃO: lembrar de editar o arquivo pv.yaml e descomentar as linhas relativas aos componentes de montagem em backend (NFS ou FSS)."
else
    echo "    - Nenhuma variável de storage preenchida. Mantendo PV/PVC desativados."
fi

# 1f. Gerenciamento dos arquivos README
echo "  - Gerenciando arquivos README..."
if [ -f "README.md" ] && [ -f "README-TEMPL.md" ]; then
    mv README.md README-INSTRUCTIONS.md
    mv README-TEMPL.md README.md
fi

# 1g. Transformação dos Arquivos de Bootstrap
echo "  - Transformando os arquivos de bootstrapping (Namespace e ExternalSecrets)..."
for ENV in dev hml prd; do
    # CORREÇÃO: Aponta diretamente para o arquivo existente, sem sufixo .template
    FINAL_FILE="bootstrap-${ENV}.yaml"
    
    # CORREÇÃO: Verifica se o arquivo final existe antes de tentar modificá-lo
    if [ -f "$FINAL_FILE" ]; then
        echo "    - Modificando ${FINAL_FILE}..."
        
        # Preenche os placeholders no arquivo final
        sed -i "s|name: namespace-${ENV}|name: ${VARS["namespace-${ENV}"]}|g" "$FINAL_FILE"
        sed -i "s|namespace: namespace-${ENV}|namespace: ${VARS["namespace-${ENV}"]}|g" "$FINAL_FILE"
        sed -i "s|name: app-template-secret|name: ${APP_SECRET_FINAL_NAME}|g" "$FINAL_FILE"
        
        # Substitui a chave da secret da aplicação (se ativada)
        if [ "$APP_SECRETS_ENABLED" = true ]; then
            ENV_UPPER=${ENV^^}
            sed -i "s|{{ONBOARD_VAULT_SECRET_KEY_${ENV_UPPER}}}|${VARS["{{ONBOARD_VAULT_SECRET_KEY_${ENV_UPPER}}}"]}|g" "$FINAL_FILE"
        fi
        
        # Substitui a chave do regcred
        sed -i "s|{{ONBOARD_VAULT_REGCRED_SECRET_KEY}}|${VARS["{{ONBOARD_VAULT_REGCRED_SECRET_KEY}}"]}|g" "$FINAL_FILE"
    else
        echo "AVISO: Arquivo de bootstrap ${FINAL_FILE} não encontrado."
    fi
done

echo "Transformação do template concluída com sucesso!"
