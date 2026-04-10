#!/usr/bin/env bash
set -uo pipefail

on_error() {
  local exit_code=$?
  local line_no=$1
  echo
  echo "ERROR: script failed at line ${line_no} with exit code ${exit_code}"
  echo "Press Enter to continue..."
  read -r
  exit "${exit_code}"
}

trap 'on_error $LINENO' ERR

create_user() {
  USER_NAME=$1

  echo "=== Creating user ${USER_NAME} ==="

  rm -f "${USER_NAME}.key" "${USER_NAME}.csr" "${USER_NAME}.crt" \
        "${USER_NAME}-csr.yaml" "${USER_NAME}-openssl.cnf"

  echo "Creating key for ${USER_NAME}"
  openssl genrsa -out "${USER_NAME}.key" 2048 || return 1

  echo "Creating OpenSSL config for ${USER_NAME}"
  cat > "${USER_NAME}-openssl.cnf" <<EOF
[ req ]
prompt = no
distinguished_name = dn

[ dn ]
CN = ${USER_NAME}
EOF

  echo "Creating CSR for ${USER_NAME}"
  openssl req -new \
    -key "${USER_NAME}.key" \
    -out "${USER_NAME}.csr" \
    -config "${USER_NAME}-openssl.cnf" || return 1

  CSR_BASE64="$(openssl base64 -A -in "${USER_NAME}.csr")" || return 1

  cat > "${USER_NAME}-csr.yaml" <<EOF
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: ${USER_NAME}-csr
spec:
  request: ${CSR_BASE64}
  signerName: kubernetes.io/kube-apiserver-client
  usages:
    - client auth
EOF

  echo "Deleting old CSR if exists"
  kubectl delete csr "${USER_NAME}-csr" --ignore-not-found=true || return 1

  echo "Applying CSR for ${USER_NAME}"
  kubectl apply -f "${USER_NAME}-csr.yaml" || return 1

  echo "Approving CSR for ${USER_NAME}"
  kubectl certificate approve "${USER_NAME}-csr" || return 1

  echo "Waiting for certificate for ${USER_NAME}"
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    CERT="$(kubectl get csr "${USER_NAME}-csr" -o jsonpath='{.status.certificate}')" || return 1
    if [ -n "${CERT}" ]; then
      printf '%s' "${CERT}" | openssl base64 -d -A -out "${USER_NAME}.crt" || return 1
      break
    fi
    sleep 1
  done

  if [ ! -s "${USER_NAME}.crt" ]; then
    echo "Certificate for ${USER_NAME} was not issued"
    return 1
  fi

  echo "Adding ${USER_NAME} to kubeconfig"
  kubectl config set-credentials "${USER_NAME}" \
    --client-certificate="${USER_NAME}.crt" \
    --client-key="${USER_NAME}.key" \
    --embed-certs=true || return 1

  echo "Done for ${USER_NAME}"
  echo
}

create_user developer1
create_user operator1
create_user devops1

echo "All users created successfully"
echo "Press Enter to close..."
read -r