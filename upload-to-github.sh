#!/usr/bin/env bash
# Публикация проекта на GitHub одной командой.
# Запуск: ./upload-to-github.sh
#
# Скрипт сам:
#   1. создаёт git-коммит;
#   2. при необходимости скачивает GitHub CLI;
#   3. просит войти в GitHub (браузер / код);
#   4. создаёт репозиторий, отправляет файлы и публикует релиз с APK.

set -euo pipefail
cd "$(dirname "$0")"

REPO_NAME="MotovskikhSolver"
DESCRIPTION="Автопрохождение карт на motovskikh.ru для Android (APK)"
VERSION="v3.0"
APK="MotovskikhSolver.apk"

say()  { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

# --- 1. Git -----------------------------------------------------------------
if ! git rev-parse --git-dir >/dev/null 2>&1; then
  say "Инициализирую git-репозиторий..."
  git init -b main
fi

if ! git config user.name >/dev/null 2>&1; then
  read -rp "Имя для git-коммитов: " GIT_NAME
  git config user.name "$GIT_NAME"
fi
if ! git config user.email >/dev/null 2>&1; then
  read -rp "Email для git-коммитов: " GIT_EMAIL
  git config user.email "$GIT_EMAIL"
fi

git add -A
if ! git diff --cached --quiet; then
  say "Создаю коммит..."
  git commit -m "MotovskikhSolver $VERSION"
else
  say "Новых изменений для коммита нет."
fi

# --- 2. GitHub CLI ----------------------------------------------------------
if ! command -v gh >/dev/null 2>&1; then
  if [ -x "$HOME/.local/bin/gh" ]; then
    export PATH="$HOME/.local/bin:$PATH"
  else
    say "Скачиваю GitHub CLI (gh) в ~/.local/bin ..."
    mkdir -p "$HOME/.local/bin"
    URL=$(curl -fsSL https://api.github.com/repos/cli/cli/releases/latest \
      | grep -o 'https://[^"]*linux_amd64\.tar\.gz' | head -n1 || true)
    [ -n "$URL" ] || die "Не удалось найти архив gh. Проверьте интернет."
    TMP=$(mktemp -d)
    trap 'rm -rf "$TMP"' EXIT
    curl -fsSL "$URL" -o "$TMP/gh.tar.gz"
    tar -xzf "$TMP/gh.tar.gz" -C "$TMP"
    install -m 0755 "$TMP"/gh_*_linux_amd64/bin/gh "$HOME/.local/bin/gh"
    rm -rf "$TMP"
    trap - EXIT
    export PATH="$HOME/.local/bin:$PATH"
  fi
fi
command -v gh >/dev/null 2>&1 || die "GitHub CLI не установлен."

# --- 3. Вход в GitHub -------------------------------------------------------
if ! gh auth status --hostname github.com >/dev/null 2>&1; then
  say "Нужно войти в GitHub. Откроется браузер (или появится ссылка и код)."
  gh auth login --hostname github.com --git-protocol https --web --skip-ssh-key
fi
gh auth setup-git

USER_LOGIN=$(gh api user --jq .login)
say "Вы вошли как: $USER_LOGIN"
FULL="$USER_LOGIN/$REPO_NAME"

# --- 4. Репозиторий ---------------------------------------------------------
if ! gh repo view "$FULL" >/dev/null 2>&1; then
  say "Создаю репозиторий $FULL ..."
  gh repo create "$REPO_NAME" --public --description "$DESCRIPTION"
else
  say "Репозиторий $FULL уже существует."
fi

if git remote get-url origin >/dev/null 2>&1; then
  git remote set-url origin "https://github.com/$FULL.git"
else
  git remote add origin "https://github.com/$FULL.git"
fi

say "Отправляю файлы на GitHub..."
git branch -M main
git push -u origin main

# --- 5. Релиз с APK ---------------------------------------------------------
if gh release view "$VERSION" --repo "$FULL" >/dev/null 2>&1; then
  say "Релиз $VERSION уже есть — обновляю APK..."
  gh release upload "$VERSION" "$APK" --clobber --repo "$FULL"
else
  say "Создаю релиз $VERSION с APK..."
  gh release create "$VERSION" "$APK" \
    --repo "$FULL" \
    --title "MotovskikhSolver $VERSION" \
    --notes "Android-приложение для автопрохождения карт на motovskikh.ru.

Скачайте \`MotovskikhSolver.apk\` ниже и установите на телефон.
Подробности — в README." \
    --latest
fi

say "Готово!"
printf '\nРепозиторий: https://github.com/%s\n' "$FULL"
printf 'Релиз:       https://github.com/%s/releases/latest\n' "$FULL"
