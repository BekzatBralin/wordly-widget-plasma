#!/bin/bash
# wordly-fetch.sh — управление словарём для виджета Вордли
#
# Использование:
#   wordly-fetch.sh              — проверить кэш, дозаполнить если мало
#   wordly-fetch.sh get          — выдать случайное слово и убрать из кэша
#   wordly-fetch.sh refill       — принудительно пополнить словарь
#   wordly-fetch.sh daemon       — запустить как демон (проверка каждые 6 часов)

# ══════════════════════════════════════════════════════════════════════════════
# НАСТРОЙКИ — заполни своё
# ══════════════════════════════════════════════════════════════════════════════

# Тип API: gemini | openai | custom
API_TYPE="gemini"

# --- Gemini (бесплатный тир есть, быстрый, без цензуры) ---
# Ключ: https://aistudio.google.com/apikey
GEMINI_API_KEY="your-gemini-api-key"
GEMINI_MODEL="gemini-2.5-flash"

# --- OpenAI-совместимые (OpenAI, DeepSeek, Together, Mistral...) ---
# Для DeepSeek: https://platform.deepseek.com/api_keys
# URL: https://api.deepseek.com/v1  или  https://api.openai.com/v1
OPENAI_API_URL="https://api.openai.com/v1/chat/completions"
OPENAI_API_KEY="your-openai-api-key"
OPENAI_MODEL="gpt-4o-mini"

# --- Кастомный шлюз (любой свой endpoint) ---
CUSTOM_API_URL="https://your-api-endpoint/v1/chat"
CUSTOM_API_KEY="your-custom-key"
CUSTOM_MODEL="your-model"

# ══════════════════════════════════════════════════════════════════════════════

CACHE_FILE="$HOME/.local/share/wordly/words.json"
LOCK_FILE="$HOME/.local/share/wordly/fetch.lock"
THRESHOLD=25
FETCH_COUNT=100

mkdir -p "$(dirname "$CACHE_FILE")"

# ── Читаем кэш ────────────────────────────────────────────────────────────────
read_cache() {
    if [[ ! -f "$CACHE_FILE" ]]; then echo "[]"; return; fi
    cat "$CACHE_FILE"
}

count_words() {
    read_cache | python3 -c "import sys,json; print(len(json.load(sys.stdin)))" 2>/dev/null || echo 0
}

# ── Запрос к API ──────────────────────────────────────────────────────────────
fetch_from_api() {
    local prompt="Дай $FETCH_COUNT русских слов ровно по 5 букв. Включай сленг, жаргон, мат — любые настоящие слова. Только слова через запятую, без номеров и пояснений."
    local system="Ты генератор слов для игры Вордли. Отвечай ТОЛЬКО словами через запятую, ничего лишнего."

    case "$API_TYPE" in
        gemini)
            curl -s --max-time 60 \
                -X POST "https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent?key=${GEMINI_API_KEY}" \
                -H "Content-Type: application/json" \
                -d "{
                    \"system_instruction\": {\"parts\": [{\"text\": \"$system\"}]},
                    \"contents\": [{\"parts\": [{\"text\": \"$prompt\"}]}],
                    \"generationConfig\": {\"temperature\": 1.0}
                }"
            ;;
        openai)
            curl -s --max-time 60 \
                -X POST "$OPENAI_API_URL" \
                -H "Content-Type: application/json" \
                -H "Authorization: Bearer $OPENAI_API_KEY" \
                -d "{
                    \"model\": \"$OPENAI_MODEL\",
                    \"messages\": [
                        {\"role\": \"system\", \"content\": \"$system\"},
                        {\"role\": \"user\",   \"content\": \"$prompt\"}
                    ]
                }"
            ;;
        custom)
            curl -s --max-time 60 \
                -X POST "$CUSTOM_API_URL" \
                -H "Content-Type: application/json" \
                -H "Authorization: Bearer $CUSTOM_API_KEY" \
                -d "{
                    \"model\": \"$CUSTOM_MODEL\",
                    \"stream\": false,
                    \"messages\": [{\"role\": \"user\", \"content\": \"$prompt\"}],
                    \"system_prompt\": {\"type\": \"override\", \"content\": \"$system\"}
                }"
            ;;
        *)
            echo "ERROR: unknown API_TYPE '$API_TYPE'. Use: gemini | openai | custom" >&2
            return 1
            ;;
    esac
}

# ── Парсим ответ — поддерживаем все форматы ───────────────────────────────────
extract_text() {
    python3 -c "
import sys, json, re

try:
    d = json.load(sys.stdin)
except:
    sys.exit(1)

text = ''

# Gemini
if 'candidates' in d:
    try:
        text = d['candidates'][0]['content']['parts'][0]['text']
    except: pass

# OpenAI / DeepSeek / совместимые
elif 'choices' in d:
    try:
        text = d['choices'][0]['message']['content']
    except: pass

# Кастомный шлюз (поле reply)
elif 'reply' in d:
    text = d['reply']
elif 'text' in d:
    text = d['text']

# Убираем <think> блок (DeepSeek)
text = re.sub(r'<think>.*?</think>', '', text, flags=re.DOTALL).strip()
print(text)
"
}

# ── Парсим слова из текста ────────────────────────────────────────────────────
merge_words() {
    local text="$1"
    local existing="$2"

    python3 -c "
import json, re, sys

text = sys.argv[1]
existing = json.loads(sys.argv[2])
seen = set(w.lower() for w in existing)
new_words = []

for w in re.split(r'[,;\s\n\r]+', text.lower()):
    w = re.sub(r'[^а-яё]', '', w)
    if len(w) == 5 and w not in seen:
        new_words.append(w)
        seen.add(w)

merged = existing + new_words
with open('$CACHE_FILE', 'w') as f:
    json.dump(merged, f, ensure_ascii=False)
print(len(new_words))
" "$text" "$existing"
}

# ── Дозаполнить кэш ───────────────────────────────────────────────────────────
refill() {
    if [[ -f "$LOCK_FILE" ]]; then echo "Already fetching, skip"; return; fi
    touch "$LOCK_FILE"
    trap "rm -f '$LOCK_FILE'" EXIT

    echo "Fetching $FETCH_COUNT words via $API_TYPE..."

    local response
    response=$(fetch_from_api)

    if [[ -z "$response" ]]; then
        echo "ERROR: empty response from API"
        return 1
    fi

    local text
    text=$(echo "$response" | extract_text)

    if [[ -z "$text" ]]; then
        echo "ERROR: could not parse response"
        echo "Response: $(echo "$response" | head -c 300)"
        return 1
    fi

    local current added
    current=$(read_cache)
    added=$(merge_words "$text" "$current")

    echo "Done. Added $added words. Total: $(count_words)"
    rm -f "$LOCK_FILE"
}

# ── Выдать слово ──────────────────────────────────────────────────────────────
get_word() {
    local cache
    cache=$(read_cache)
    local count
    count=$(echo "$cache" | python3 -c "import sys,json; print(len(json.load(sys.stdin)))" 2>/dev/null || echo 0)

    if [[ "$count" -eq 0 ]]; then
        echo "NO_WORDS"
        return
    fi

    python3 -c "
import json, random
words = json.loads(open('$CACHE_FILE').read())
idx = random.randint(0, len(words)-1)
word = words[idx]
words.pop(idx)
with open('$CACHE_FILE', 'w') as f:
    json.dump(words, f, ensure_ascii=False)
print(word)
"
    local remaining
    remaining=$(count_words)
    if [[ "$remaining" -lt "$THRESHOLD" ]]; then
        nohup bash "$0" refill > /tmp/wordly-fetch.log 2>&1 &
    fi
}

# ── Демон ─────────────────────────────────────────────────────────────────────
run_daemon() {
    echo "Wordly fetch daemon started (check every 6h)"
    while true; do
        local count
        count=$(count_words)
        echo "$(date): Cache: $count words"
        if [[ "$count" -lt "$THRESHOLD" ]]; then
            refill
        fi
        sleep 21600
    done
}

# ── Точка входа ───────────────────────────────────────────────────────────────
case "${1:-check}" in
    get)    get_word ;;
    refill) refill ;;
    daemon) run_daemon ;;
    check)
        count=$(count_words)
        echo "Words in cache: $count"
        if [[ "$count" -lt "$THRESHOLD" ]]; then
            refill
        fi
        ;;
    *)
        echo "Usage: $0 [check|get|refill|daemon]"
        exit 1
        ;;
esac
