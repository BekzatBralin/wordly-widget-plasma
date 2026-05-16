import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    width: 380
    height: 500

    preferredRepresentation: Plasmoid.fullRepresentation

    // Вычисляем home из пути к плазмоиду: .../home/USER/.local/share/plasma/...
    readonly property string homeDir: {
        var url = Qt.resolvedUrl("main.qml").toString()
        var m = url.match(/^file:\/\/(\/[^/]+\/[^/]+)\//)
        return m ? m[1] : "/home/user"
    }
    readonly property string wordsUrl: "file://" + homeDir + "/.local/share/wordly/words.json"

    // ── Состояние игры ────────────────────────────────────────────────────────
    property string secretWord: ""
    property int currentRow: 0
    property int currentCol: 0
    property string currentGuess: ""
    property bool gameOver: false
    property bool gameWon: false
    property string message: ""
    property var board: []
    property var keyStates: ({})
    property int boardVersion: 0
    property bool loadingWord: false

    // ── Цвета ─────────────────────────────────────────────────────────────────
    readonly property color clrSurface: "#22ffffff"
    readonly property color clrBorder:  "#44ffffff"
    readonly property color clrText:    "#ffffff"
    readonly property color clrSubtext: "#aaaaaa"
    readonly property color clrCorrect: "#538d4e"
    readonly property color clrPresent: "#b59f3b"
    readonly property color clrAbsent:  "#44ffffff"

    // ── Старт ─────────────────────────────────────────────────────────────────
    Component.onCompleted: {
        initBoard()
        loadingWord = true
        showMessage("Загружаю...")
        readWordFromFile()
    }

    // ── Читаем файл и берём слово ─────────────────────────────────────────────
    function readWordFromFile() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", wordsUrl, true)
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return

            console.log("WORDLY file status:", xhr.status, "len:", xhr.responseText.length)

            if (xhr.responseText.length === 0) {
                showMessage("Файл пуст — запусти wordly-fetch.sh")
                loadingWord = false
                return
            }

            try {
                var words = JSON.parse(xhr.responseText)
                if (!Array.isArray(words) || words.length === 0) {
                    showMessage("Нет слов — запусти wordly-fetch.sh")
                    loadingWord = false
                    return
                }

                // Берём случайное слово
                var idx = Math.floor(Math.random() * words.length)
                var word = words[idx].toLowerCase().trim()

                // Убираем из массива и сохраняем
                words.splice(idx, 1)
                writeWordsToFile(words)

                applyNewWord(word)

            } catch(e) {
                console.error("WORDLY parse error:", e)
                showMessage("Ошибка чтения файла")
                loadingWord = false
            }
        }
        xhr.send()
    }

    // ── Пишем обновлённый файл ────────────────────────────────────────────────
    function writeWordsToFile(words) {
        var xhr = new XMLHttpRequest()
        xhr.open("PUT", wordsUrl, true)
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.send(JSON.stringify(words, null, 0))
        // PUT к file:// — Qt поддерживает, ошибки игнорируем
        // если не запишет — просто слово вернётся в следующий раз
    }

    // ── Применяем слово ───────────────────────────────────────────────────────
    function applyNewWord(word) {
        secretWord = word
        loadingWord = false
        currentRow = 0; currentCol = 0; currentGuess = ""
        gameOver = false; gameWon = false; message = ""
        keyStates = {}
        initBoard()
    }

    function initBoard() {
        board = []
        for (var r = 0; r < 6; r++) {
            var row = []
            for (var c = 0; c < 5; c++) row.push({ letter: "", state: 0 })
            board.push(row)
        }
        boardVersion++
    }

    function startNewGame() {
        loadingWord = true
        showMessage("Загружаю...")
        readWordFromFile()
    }

    // ── Игровая логика ────────────────────────────────────────────────────────
    function addLetter(letter) {
        if (gameOver || loadingWord || currentCol >= 5) return
        var nb = JSON.parse(JSON.stringify(board))
        nb[currentRow][currentCol] = { letter: letter, state: 1 }
        board = nb; currentGuess += letter; currentCol++; boardVersion++
    }

    function removeLetter() {
        if (gameOver || loadingWord || currentCol <= 0) return
        currentCol--
        currentGuess = currentGuess.slice(0, -1)
        var nb = JSON.parse(JSON.stringify(board))
        nb[currentRow][currentCol] = { letter: "", state: 0 }
        board = nb; boardVersion++
    }

    function submitGuess() {
        if (gameOver || loadingWord) return
        if (currentCol < 5) { showMessage("Мало букв!"); return }

        var guess = currentGuess
        var sArr = secretWord.split(""), gArr = guess.split("")
        var result = [], used = [false,false,false,false,false]

        for (var i = 0; i < 5; i++) {
            if (gArr[i] === sArr[i]) { result[i] = 2; used[i] = true }
            else result[i] = 4
        }
        for (var i = 0; i < 5; i++) {
            if (result[i] === 2) continue
            for (var j = 0; j < 5; j++) {
                if (!used[j] && gArr[i] === sArr[j]) { result[i] = 3; used[j] = true; break }
            }
        }

        var nb = JSON.parse(JSON.stringify(board))
        var nks = JSON.parse(JSON.stringify(keyStates))
        for (var i = 0; i < 5; i++) {
            nb[currentRow][i] = { letter: gArr[i], state: result[i] }
            if ((nks[gArr[i]] || 0) < result[i]) nks[gArr[i]] = result[i]
        }
        board = nb; keyStates = nks; boardVersion++

        if (guess === secretWord) {
            gameWon = true; gameOver = true; showMessage("Молодец! 🎉")
        } else if (currentRow >= 5) {
            gameOver = true; showMessage("Слово: " + secretWord.toUpperCase())
        }

        currentRow++; currentCol = 0; currentGuess = ""
    }

    function showMessage(msg) {
        message = msg
        messageTimer.restart()
    }

    Timer {
        id: messageTimer
        interval: 3000
        onTriggered: if (!gameOver) message = ""
    }

    // ── UI ────────────────────────────────────────────────────────────────────
    fullRepresentation: Rectangle {
        color: "transparent"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 8

            Item {
                Layout.fillWidth: true
                height: 36

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    visible: loadingWord
                    text: "⟳"
                    color: clrPresent
                    font.pixelSize: 16
                    RotationAnimator on rotation {
                        running: loadingWord
                        from: 0; to: 360; duration: 1200
                        loops: Animation.Infinite
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: "ВОРДЛИ"
                    color: clrText
                    font.pixelSize: 22; font.bold: true; font.letterSpacing: 6
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32; height: 32; radius: 8
                    color: ngMa.containsMouse ? clrBorder : "transparent"
                    Text { anchors.centerIn: parent; text: "↺"; color: clrSubtext; font.pixelSize: 20 }
                    MouseArea {
                        id: ngMa; anchors.fill: parent
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: startNewGame()
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: clrBorder; opacity: 0.5 }

            Item {
                Layout.fillWidth: true
                height: 26
                Rectangle {
                    anchors.centerIn: parent
                    visible: message !== ""
                    color: gameWon ? clrCorrect : (gameOver ? "#8b3a3a" : "#333740")
                    radius: 8; height: 24; width: msgTxt.width + 24
                    Text {
                        id: msgTxt; anchors.centerIn: parent
                        text: message; color: clrText
                        font.pixelSize: 13; font.bold: true
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                property int _v: boardVersion

                Grid {
                    anchors.centerIn: parent
                    rows: 6; columns: 5; spacing: 6

                    Repeater {
                        model: 30
                        delegate: Rectangle {
                            property int row: Math.floor(index / 5)
                            property int col: index % 5
                            property var cell: board.length > 0 ? board[row][col] : {letter:"",state:0}
                            property int _v: boardVersion

                            width: 54; height: 54; radius: 6
                            color: cell.state===2 ? clrCorrect : cell.state===3 ? clrPresent : cell.state===4 ? clrAbsent : clrSurface
                            border.color: cell.state>=2 ? "transparent" : cell.state===1 ? clrText : clrBorder
                            border.width: 2

                            Behavior on color { ColorAnimation { duration: 200 } }

                            Text {
                                anchors.centerIn: parent
                                text: cell.letter.toUpperCase()
                                color: clrText; font.pixelSize: 22; font.bold: true
                            }

                            property bool justTyped: cell.state===1 && cell.letter!==""
                            onJustTypedChanged: if (justTyped) bounce.start()

                            SequentialAnimation {
                                id: bounce
                                NumberAnimation { target: parent; property: "scale"; to: 1.12; duration: 60 }
                                NumberAnimation { target: parent; property: "scale"; to: 1.0;  duration: 80 }
                            }
                        }
                    }
                }
            }
        }

        focus: true
        Keys.onPressed: function(event) {
            event.accepted = true
            var key = event.text.toLowerCase()
            if (/^[а-яё]$/.test(key)) { addLetter(key); return }
            if (event.key === Qt.Key_Backspace) removeLetter()
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) submitGuess()
        }

        MouseArea {
            anchors.fill: parent
            propagateComposedEvents: true
            onClicked: { parent.forceActiveFocus(); mouse.accepted = false }
            onPressed: function(mouse) { mouse.accepted = false }
        }
    }

    compactRepresentation: Text {
        text: "W"; color: clrText
        font.pixelSize: 18; font.bold: true
        anchors.centerIn: parent
        MouseArea { anchors.fill: parent; onClicked: root.expanded = !root.expanded }
    }
}
