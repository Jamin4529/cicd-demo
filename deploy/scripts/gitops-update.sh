#!/bin/sh
set -e
IMG_NAME="$1"
NEW_TAG="$2"
FILE="deploy/overlays/prod/kustomization.yaml"

git config user.name "jenkins-ci"
git config user.email "jenkins@cicd.local"

ASKPASS=$(mktemp)
trap 'rm -f "$ASKPASS"' EXIT
cat > "$ASKPASS" <<'APEOF'
#!/bin/sh
case "$1" in
  *Username*) echo "$GIT_USER" ;;
  *Password*) echo "$GIT_PWD" ;;
esac
APEOF
chmod +x "$ASKPASS"

GIT_ASKPASS="$ASKPASS" git fetch origin master
git checkout -B master origin/master

awk -v img="$IMG_NAME" -v tag="$NEW_TAG" '
  $0 ~ "- name: " img "$" { found=1 }
  found && /newTag:/ { sub(/newTag: .*/, "newTag: " tag); found=0 }
  { print }
' "$FILE" > "${FILE}.tmp"
mv "${FILE}.tmp" "$FILE"

if git diff --quiet "$FILE"; then
  echo "No tag change for ${IMG_NAME}:${NEW_TAG}"
  exit 0
fi

git add "$FILE"
git commit -m "deploy(prod): update ${IMG_NAME##*/} tag to ${NEW_TAG} [skip ci]"
GIT_ASKPASS="$ASKPASS" git push origin HEAD:master

kubectl -n argocd patch application cicd-prod --type merge \
  -p '{"metadata":{"annotations":{"argocd.argoproj.io/refresh":"hard"}}}'
