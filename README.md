# Вордли — KDE Plasma 6 Widget

Игра Вордли прямо на рабочем столе KDE Plasma 6.  
Угадай слово за 6 попыток. Слова на русском, генерирует AI — включая сленг и мат.

![Plasma 6](https://img.shields.io/badge/KDE_Plasma-6-blue)
![QML](https://img.shields.io/badge/QML-Qt6-green)

## Как работает

- **Виджет** (`com.example.wordly/`) — нативный QML виджет для Plasma 6
- **Скрипт** (`wordly-fetch.sh`) — запрашивает слова у AI, хранит в `~/.local/share/wordly/words.json`
- Когда слов меньше 25 — скрипт автоматически пополняет кэш в фоне

## Поддерживаемые API

| API | Скорость | Бесплатный тир | Примечание |
|-----|----------|---------------|------------|
| **Gemini** | ⚡ Быстро | ✅ Да | Рекомендуется |
| **OpenAI** | ⚡ Быстро | ❌ Нет | GPT-4o-mini дёшев |
| **DeepSeek** | 🐢 Медленно | ❌ Нет | Думает вслух, но работает |
| **Любой OpenAI-совместимый** | — | — | Together, Mistral и т.д. |

## Установка

### 1. Разрешить QML читать и писать локальные файлы

Plasma блокирует это по умолчанию. Нужно один раз:

```bash
mkdir -p ~/.config/plasma-workspace/env/
cat > ~/.config/plasma-workspace/env/wordly.sh << 'EOF'
export QML_XHR_ALLOW_FILE_READ=1
export QML_XHR_ALLOW_FILE_WRITE=1
EOF
```

**Перезагрузись** — без этого виджет не найдёт слова.

### 2. Установить виджет

```bash
cp -r com.example.wordly ~/.local/share/plasma/plasmoids/
```

### 3. Настроить скрипт

Открой `wordly-fetch.sh` и в начале файла:

**Для Gemini** (рекомендуется, есть бесплатный тир):
```bash
API_TYPE="gemini"
GEMINI_API_KEY="your-key-here"   # https://aistudio.google.com/apikey
```

**Для OpenAI:**
```bash
API_TYPE="openai"
OPENAI_API_KEY="your-key-here"
OPENAI_MODEL="gpt-4o-mini"
```

**Для DeepSeek:**
```bash
API_TYPE="openai"
OPENAI_API_URL="https://api.deepseek.com/v1/chat/completions"
OPENAI_API_KEY="your-deepseek-key"
OPENAI_MODEL="deepseek-chat"
```

### 4. Скопировать скрипт и заполнить словарь

```bash
mkdir -p ~/.local/share/wordly/
cp wordly-fetch.sh ~/.local/share/wordly/
chmod +x ~/.local/share/wordly/wordly-fetch.sh

# Первый запуск — заполнить кэш
bash ~/.local/share/wordly/wordly-fetch.sh refill
```

Должно сказать `Done. Added X words. Total: X`

### 5. Добавить виджет на рабочий стол

```bash
plasmashell --replace &
```

ПКМ на рабочем столе → Добавить виджеты → найди **Вордли**.

## Управление

| Клавиша | Действие |
|---------|----------|
| Русские буквы | Ввод буквы |
| Backspace | Удалить букву |
| Enter | Подтвердить слово |
| ↺ | Новая игра |

> Кликни на виджет перед игрой — Plasma не даёт фокус клавиатуры автоматически.

## Цвета

🟩 Зелёный — буква на своём месте  
🟨 Жёлтый — буква есть в слове, не на своём месте  
⬜ Серый — буквы нет в слове

## Команды скрипта

```bash
wordly-fetch.sh check    # посмотреть сколько слов в кэше
wordly-fetch.sh refill   # принудительно пополнить (~100 слов)
wordly-fetch.sh get      # взять одно слово (для теста)
wordly-fetch.sh daemon   # запустить как демон (проверка каждые 6 часов)
```

## Зависимости

- KDE Plasma 6
- `python3`
- `curl`
