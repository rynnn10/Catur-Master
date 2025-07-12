document.addEventListener("DOMContentLoaded", () => {
  // =======================================================
  //  1. DEKLARASI ELEMEN & VARIABEL
  // =======================================================

  const boardWrapper = document.querySelector(".board-wrapper");
  const startMenu = document.getElementById("start-menu");
  const gameContainer = document.getElementById("game-container");
  const playVsPlayerBtn = document.getElementById("play-vs-player-btn");
  const showAiLevelsBtn = document.getElementById("show-ai-levels-btn");
  const boardElement = document.getElementById("chess-board");
  const undoBtn = document.getElementById("undo-btn");
  const themeBtn = document.getElementById("theme-btn");
  const swapColorBtn = document.getElementById("swap-color-btn");
  const menuToggleBtn = document.getElementById("menu-toggle-btn");
  const gameMenu = document.getElementById("game-menu");
  const menuHomeBtn = document.getElementById("menu-home-btn");
  const menuResetBtn = document.getElementById("menu-reset-btn");
  const menuSoundBtn = document.getElementById("menu-sound-btn");
  const statusBar = document.getElementById("status-bar");
  const whiteCapturedElement = document.getElementById("white-captured");
  const blackCapturedElement = document.getElementById("black-captured");
  const promotionModal = document.getElementById("promotion-modal");
  const promotionChoices = document.querySelector(".promotion-choices");
  const levelSelectionModal = document.getElementById("level-selection-modal");
  const aiLevelButtons = document.querySelectorAll(".ai-level-btn");
  const closeModalButtons = document.querySelectorAll(".close-modal-btn");
  const checkModal = document.getElementById("check-modal");
  const gameOverModal = document.getElementById("game-over-modal");
  const gameOverTitle = document.getElementById("game-over-title");
  const gameOverMessage = document.getElementById("game-over-message");
  const playAgainBtn = document.getElementById("play-again-btn");
  const mainMenuBtn = document.getElementById("main-menu-btn");
  const colorIndicatorIcon = document.getElementById("color-indicator-icon");
  const colorIndicatorText = document.getElementById("color-indicator-text");
  const GAME_STATE_KEY = "chess_game_state";

  let isSoundOn = true;
  let hasUserInteracted = false;
  let boardState = [],
    currentPlayer = "w",
    selectedSquare = null,
    legalMoves = [];
  let moveHistory = [],
    enPassantTarget = null,
    castlingRights = { w: { k: true, q: true }, b: { k: true, q: true } };
  let isGameOver = false,
    gameMode = "player",
    aiDifficulty = "medium";
  let capturedPieces = { w: [], b: [] },
    lastMove = { from: null, to: null };
  let playerColor = "w";
  let aiMoveTimeout = null;
  let aiMoveDelay = 2000; // Default 500ms, bisa disesuaikan

  const pieces = {
    wK: "♔",
    wQ: "♕",
    wR: "♖",
    wB: "♗",
    wN: "♘",
    wP: "♙",
    bK: "♚",
    bQ: "♛",
    bR: "♜",
    bB: "♝",
    bN: "♞",
    bP: "♟",
  };
  const pieceValues = { P: 100, N: 320, B: 330, R: 500, Q: 900, K: 20000 };
  const sounds = {
    start: new Audio("gmmulai.mp3"),
    move: new Audio("gerak.mp3"),
    check: new Audio("skak.mp3"),
    win: new Audio("menang.wav"),
    lose: new Audio("kalah.mp3"),
    draw: new Audio("seri.mp3"),
  };
  const backsound = new Audio("backsound.mp3");
  backsound.loop = true;
  const themes = ["", "dark-theme", "green-theme", "blue-theme"];
  let currentThemeIndex = 0;
  const backgroundImages = [
    "assets/bg1.png",
    "assets/bg2.png",
    "assets/bg3.png",
    "assets/bg4.png",
    "assets/bg5.png",
  ];
  // Di bagian deklarasi variabel, tambahkan:
  const shareBtn = document.getElementById("share-btn");

  // Di bagian event listeners, tambahkan:
  shareBtn.addEventListener("click", shareGameResult);

  // Tambahkan fungsi baru untuk berbagi hasil permainan
  async function shareGameResult() {
    try {
      // Sembunyikan modal sementara untuk mengambil screenshot
      gameOverModal.classList.add("hidden");

      // Tunggu sejenak agar modal benar-benar tersembunyi
      await new Promise((resolve) => setTimeout(resolve, 100));

      // Ambil screenshot dari board-wrapper
      const boardWrapper = document.querySelector(".board-wrapper");
      const canvas = await html2canvas(boardWrapper, {
        backgroundColor: null,
        scale: 2, // Untuk kualitas yang lebih baik
      });

      // Tampilkan kembali modal
      gameOverModal.classList.remove("hidden");

      // Konversi canvas ke blob
      canvas.toBlob(async (blob) => {
        const file = new File([blob], "chess_result.png", {
          type: "image/png",
        });

        // Cek apakah Web Share API didukung
        if (navigator.share) {
          try {
            await navigator.share({
              title: "Hasil Permainan Catur",
              text: `Saya baru saja ${gameOverTitle.textContent.toLowerCase()} dalam permainan catur!`,
              files: [file],
            });
          } catch (err) {
            console.log("Error sharing:", err);
            fallbackShare(canvas);
          }
        } else {
          fallbackShare(canvas);
        }
      }, "image/png");
    } catch (error) {
      console.error("Error generating screenshot:", error);
      gameOverModal.classList.remove("hidden");
      alert("Gagal membuat screenshot. Silakan coba lagi.");
    }
  }

  function fallbackShare(canvas) {
    // Fallback untuk browser yang tidak mendukung Web Share API
    const dataUrl = canvas.toDataURL("image/png");
    const link = document.createElement("a");
    link.download = "chess_result.png";
    link.href = dataUrl;

    // Buat popup untuk opsi berbagi
    const shareModal = document.createElement("div");
    shareModal.className = "modal-overlay";
    shareModal.innerHTML = `
    <div class="modal-content">
      <h2>Bagikan Hasil Permainan</h2>
      <p>Simpan gambar atau bagikan melalui:</p>
      <div class="share-options">
        <a href="https://www.facebook.com/sharer/sharer.php?u=${encodeURIComponent(
          dataUrl
        )}" target="_blank">
          <i class="fab fa-facebook"></i> Facebook
        </a>
        <a href="https://twitter.com/intent/tweet?text=Saya baru saja ${encodeURIComponent(
          gameOverTitle.textContent.toLowerCase()
        )} dalam permainan catur!&url=${encodeURIComponent(
      dataUrl
    )}" target="_blank">
          <i class="fab fa-twitter"></i> Twitter
        </a>
        <a href="#" id="download-image">
          <i class="fas fa-download"></i> Simpan Gambar
        </a>
      </div>
      <button class="close-share-modal">Tutup</button>
    </div>
  `;

    document.body.appendChild(shareModal);

    // Event listener untuk tombol download
    shareModal
      .querySelector("#download-image")
      .addEventListener("click", (e) => {
        e.preventDefault();
        link.click();
      });

    // Event listener untuk tombol tutup
    shareModal
      .querySelector(".close-share-modal")
      .addEventListener("click", () => {
        document.body.removeChild(shareModal);
      });
  }
  // =======================================================
  //  2. DEKLARASI FUNGSI
  // =======================================================
  // Fungsi untuk menyimpan state game
  function saveGameState() {
    const gameState = {
      boardState,
      currentPlayer,
      moveHistory,
      enPassantTarget,
      castlingRights,
      isGameOver,
      gameMode,
      aiDifficulty,
      capturedPieces,
      lastMove,
      playerColor,
    };
    localStorage.setItem(GAME_STATE_KEY, JSON.stringify(gameState));
  }
  // Fungsi untuk memuat state game
  function loadGameState() {
    const savedState = localStorage.getItem(GAME_STATE_KEY);
    if (savedState) {
      const gameState = JSON.parse(savedState);

      boardState = gameState.boardState;
      currentPlayer = gameState.currentPlayer;
      moveHistory = gameState.moveHistory;
      enPassantTarget = gameState.enPassantTarget;
      castlingRights = gameState.castlingRights;
      isGameOver = gameState.isGameOver;
      gameMode = gameState.gameMode;
      aiDifficulty = gameState.aiDifficulty;
      capturedPieces = gameState.capturedPieces;
      lastMove = gameState.lastMove;
      playerColor = gameState.playerColor;

      return true;
    }
    return false;
  }

  // Fungsi untuk menghapus state game yang tersimpan
  function clearSavedGame() {
    localStorage.removeItem(GAME_STATE_KEY);
  }
  const playSound = (sound) => {
    if (!isSoundOn || !hasUserInteracted) return;
    sound.currentTime = 0;
    sound.play().catch((e) => {});
  };
  function isValid(row, col) {
    return row >= 0 && row < 8 && col >= 0 && col < 8;
  }
  function getSquareElement(row, col) {
    return boardElement.querySelector(`[data-row='${row}'][data-col='${col}']`);
  }
  function simulateMove(board, move) {
    const newBoard = JSON.parse(JSON.stringify(board));
    const pieceToMove = newBoard[move.from.row][move.from.col];
    newBoard[move.to.row][move.to.col] = pieceToMove;
    newBoard[move.from.row][move.from.col] = null;
    return newBoard;
  }
  function findKing(color, board) {
    const king = color + "K";
    for (let r = 0; r < 8; r++)
      for (let c = 0; c < 8; c++)
        if (board[r][c] === king) return { row: r, col: c };
    return null;
  }
  function setRandomBackground() {
    const randomIndex = Math.floor(Math.random() * backgroundImages.length);
    document.body.style.backgroundImage = `url('${backgroundImages[randomIndex]}')`;
  }

  function toggleTheme() {
    const currentTheme = themes[currentThemeIndex];
    if (currentTheme) {
      document.body.classList.remove(currentTheme);
    }
    currentThemeIndex = (currentThemeIndex + 1) % themes.length;
    const newTheme = themes[currentThemeIndex];
    if (newTheme) {
      document.body.classList.add(newTheme);
    }
  }

  // Temukan fungsi showStartMenu dan ubah menjadi seperti ini:
  function showStartMenu() {
    if (aiMoveTimeout) {
      clearTimeout(aiMoveTimeout);
      aiMoveTimeout = null;
    }
    if (isSoundOn) backsound.pause();
    gameContainer.classList.add("hidden");
    gameOverModal.classList.add("hidden");
    levelSelectionModal.classList.add("hidden");
    startMenu.classList.remove("hidden");
    gameMenu.classList.add("hidden");
    updateColorIndicator();

    // Hapus tombol lanjutkan yang mungkin sudah ada sebelumnya
    const existingContinueBtn = document.getElementById("continue-game-btn");
    if (existingContinueBtn) {
      existingContinueBtn.remove();
      const description = document.querySelector(".game-mode-description");
      if (description) description.remove();
    }

    // Periksa apakah ada game yang tersimpan
    const savedState = localStorage.getItem(GAME_STATE_KEY);
    if (savedState) {
      try {
        const gameState = JSON.parse(savedState);

        // Hanya tampilkan tombol lanjutkan jika mode permainan sama dengan yang tersimpan
        const menuButtons = document.querySelector(".menu-buttons");
        const continueButton = document.createElement("button");
        continueButton.id = "continue-game-btn";
        continueButton.innerHTML =
          '<i class="fa-solid fa-play"></i> Lanjutkan Permainan';

        // Tambahkan deskripsi mode permainan
        const gameModeDescription = document.createElement("p");
        gameModeDescription.className = "game-mode-description";
        gameModeDescription.style.fontSize = "0.9rem";
        gameModeDescription.style.marginTop = "0.5rem";
        gameModeDescription.style.opacity = "0.7";

        if (gameState.gameMode === "player") {
          gameModeDescription.textContent = "Mode: Pemain vs Pemain";
        } else {
          gameModeDescription.textContent = `Mode: vs AI (${
            gameState.aiDifficulty === "easy"
              ? "Mudah"
              : gameState.aiDifficulty === "medium"
              ? "Sedang"
              : "Sulit"
          })`;
        }

        // Sisipkan sebelum tombol pertama
        menuButtons.insertBefore(continueButton, menuButtons.firstChild);
        menuButtons.insertBefore(gameModeDescription, menuButtons.firstChild);

        continueButton.addEventListener("click", () => {
          initGame(gameState.gameMode, false); // Muat game yang tersimpan
        });
      } catch (e) {
        console.error("Error parsing saved game state:", e);
        localStorage.removeItem(GAME_STATE_KEY);
      }
    }
  }

  function updateStatus(message) {
    statusBar.style.animation = "none";
    requestAnimationFrame(() => {
      statusBar.style.animation = "";
    });
    statusBar.textContent = message;
  }
  function showCheckPopup() {
    checkModal.classList.remove("hidden");
    playSound(sounds.check);
    setTimeout(() => checkModal.classList.add("hidden"), 1500);
  }
  function showGameOverPopup(title, message) {
    gameOverTitle.textContent = title;
    gameOverMessage.textContent = message;
    gameOverModal.classList.remove("hidden");

    // Hapus game state yang tersimpan saat game over
    clearSavedGame();
  }

  function updateColorIndicator() {
    if (playerColor === "w") {
      colorIndicatorIcon.textContent = "♔";
      colorIndicatorText.textContent = "Putih";
    } else {
      colorIndicatorIcon.textContent = "♚";
      colorIndicatorText.textContent = "Hitam";
    }
  }

  function renderBoard() {
    boardElement.innerHTML = "";
    boardWrapper.classList.toggle("flipped", playerColor === "b");
    for (let r = 0; r < 8; r++) {
      for (let c = 0; c < 8; c++) {
        const square = document.createElement("div");
        square.dataset.row = r;
        square.dataset.col = c;
        square.classList.add("square", (r + c) % 2 === 0 ? "light" : "dark");
        if (lastMove.from?.row === r && lastMove.from?.col === c)
          square.classList.add("last-move-from");
        if (lastMove.to?.row === r && lastMove.to?.col === c)
          square.classList.add("last-move-to");
        const piece = boardState[r][c];
        if (piece) {
          const pieceEl = document.createElement("span");
          pieceEl.classList.add("piece");
          pieceEl.textContent = pieces[piece];
          square.appendChild(pieceEl);
        }
        if (
          isKingInCheck(currentPlayer, boardState) &&
          findKing(currentPlayer, boardState)?.row === r &&
          findKing(currentPlayer, boardState)?.col === c
        ) {
          square.classList.add("check");
        }
        boardElement.appendChild(square);
      }
    }
  }

  function renderCapturedPieces() {
    // Logika ini disederhanakan karena papan tidak lagi dibalik secara logika
    whiteCapturedElement.innerHTML = capturedPieces.b
      .map((p) => `<span class="piece">${pieces[p]}</span>`)
      .join("");
    blackCapturedElement.innerHTML = capturedPieces.w
      .map((p) => `<span class="piece">${pieces[p]}</span>`)
      .join("");
  }

  function removeHighlights() {
    document
      .querySelectorAll(".selected,.last-move-from,.last-move-to")
      .forEach((el) =>
        el.classList.remove("selected", "last-move-from", "last-move-to")
      );
    document.querySelectorAll(".legal-move-dot").forEach((el) => el.remove());
  }
  function highlightSquares() {
    removeHighlights();
    if (selectedSquare) {
      getSquareElement(selectedSquare.row, selectedSquare.col).classList.add(
        "selected"
      );
      legalMoves.forEach((move) => {
        const dot = document.createElement("div");
        dot.classList.add("legal-move-dot");
        getSquareElement(move.row, move.col).appendChild(dot);
      });
    }
  }

  // FUNGSI flipBoardState() DIHAPUS DARI SINI

  function getSlidingMoves(row, col, color, board, directions) {
    const moves = [];
    directions.forEach(([dr, dc]) => {
      let r = row + dr,
        c = col + dc;
      while (isValid(r, c)) {
        if (board[r][c]) {
          if (board[r][c][0] !== color) moves.push({ row: r, col: c });
          break;
        }
        moves.push({ row: r, col: c });
        r += dr;
        c += dc;
      }
    });
    return moves;
  }
  function getRookMoves(row, col, color, board) {
    return getSlidingMoves(row, col, color, board, [
      [-1, 0],
      [1, 0],
      [0, -1],
      [0, 1],
    ]);
  }
  function getBishopMoves(row, col, color, board) {
    return getSlidingMoves(row, col, color, board, [
      [-1, -1],
      [-1, 1],
      [1, -1],
      [1, 1],
    ]);
  }
  function getQueenMoves(row, col, color, board) {
    return [
      ...getRookMoves(row, col, color, board),
      ...getBishopMoves(row, col, color, board),
    ];
  }
  function getKnightMoves(row, col, color, board) {
    const moves = [];
    [
      [-2, -1],
      [-2, 1],
      [-1, -2],
      [-1, 2],
      [1, -2],
      [1, 2],
      [2, -1],
      [2, 1],
    ].forEach(([dr, dc]) => {
      const r = row + dr,
        c = col + dc;
      if (isValid(r, c) && (!board[r][c] || board[r][c][0] !== color)) {
        moves.push({ row: r, col: c });
      }
    });
    return moves;
  }
  function getPawnMoves(row, col, color, board) {
    const moves = [];
    const direction = color === "w" ? -1 : 1;
    const startRow = color === "w" ? 6 : 1;
    if (isValid(row + direction, col) && !board[row + direction][col]) {
      moves.push({ row: row + direction, col });
      if (row === startRow && !board[row + 2 * direction][col]) {
        moves.push({ row: row + 2 * direction, col });
      }
    }
    [col - 1, col + 1].forEach((c) => {
      if (isValid(row + direction, c)) {
        if (
          board[row + direction][c] &&
          board[row + direction][c][0] !== color
        ) {
          moves.push({ row: row + direction, col: c });
        }
        if (
          enPassantTarget &&
          enPassantTarget.row === row + direction &&
          enPassantTarget.col === c
        ) {
          moves.push({ row: row + direction, col: c });
        }
      }
    });
    return moves;
  }
  function getKingMoves(row, col, color, board) {
    const moves = [];
    [
      [-1, -1],
      [-1, 0],
      [-1, 1],
      [0, -1],
      [0, 1],
      [1, -1],
      [1, 0],
      [1, 1],
    ].forEach(([dr, dc]) => {
      const r = row + dr,
        c = col + dc;
      if (isValid(r, c) && (!board[r][c] || board[r][c][0] !== color)) {
        moves.push({ row: r, col: c });
      }
    });
    if (!isKingInCheck(color, board)) {
      if (
        castlingRights[color].k &&
        !board[row][5] &&
        !board[row][6] &&
        !isSquareAttacked(row, 5, color, board) &&
        !isSquareAttacked(row, 6, color, board)
      ) {
        moves.push({ row, col: 6 });
      }
      if (
        castlingRights[color].q &&
        !board[row][1] &&
        !board[row][2] &&
        !board[row][3] &&
        !isSquareAttacked(row, 2, color, board) &&
        !isSquareAttacked(row, 3, color, board)
      ) {
        moves.push({ row, col: 2 });
      }
    }
    return moves;
  }
  function getRawMovesForPiece(row, col, piece, board) {
    const color = piece[0];
    switch (piece.substring(1)) {
      case "P": {
        const moves = [];
        const direction = color === "w" ? -1 : 1;
        if (isValid(row + direction, col - 1))
          moves.push({ row: row + direction, col: col - 1 });
        if (isValid(row + direction, col + 1))
          moves.push({ row: row + direction, col: col + 1 });
        return moves;
      }
      case "K": {
        const moves = [];
        [
          [-1, -1],
          [-1, 0],
          [-1, 1],
          [0, -1],
          [0, 1],
          [1, -1],
          [1, 0],
          [1, 1],
        ].forEach(([dr, dc]) => {
          if (isValid(row + dr, col + dc)) {
            moves.push({ row: row + dr, col: col + dc });
          }
        });
        return moves;
      }
      case "R":
        return getRookMoves(row, col, color, board);
      case "N":
        return getKnightMoves(row, col, color, board);
      case "B":
        return getBishopMoves(row, col, color, board);
      case "Q":
        return getQueenMoves(row, col, color, board);
      default:
        return [];
    }
  }
  function getLegalMovesForPiece(row, col, piece, currentBoard) {
    let moves = [];
    const color = piece[0];
    switch (piece.substring(1)) {
      case "P":
        moves = getPawnMoves(row, col, color, currentBoard);
        break;
      case "R":
        moves = getRookMoves(row, col, color, currentBoard);
        break;
      case "N":
        moves = getKnightMoves(row, col, color, currentBoard);
        break;
      case "B":
        moves = getBishopMoves(row, col, color, currentBoard);
        break;
      case "Q":
        moves = getQueenMoves(row, col, color, currentBoard);
        break;
      case "K":
        moves = getKingMoves(row, col, color, currentBoard);
        break;
    }
    return moves.filter((move) => {
      const tempBoard = simulateMove(currentBoard, {
        from: { row, col },
        to: move,
      });
      return !isKingInCheck(color, tempBoard);
    });
  }

  function isKingInCheck(kingColor, board) {
    const kingPos = findKing(kingColor, board);
    return (
      kingPos && isSquareAttacked(kingPos.row, kingPos.col, kingColor, board)
    );
  }
  function isSquareAttacked(row, col, attackedColor, board) {
    const opponentColor = attackedColor === "w" ? "b" : "w";
    for (let r = 0; r < 8; r++) {
      for (let c = 0; c < 8; c++) {
        const piece = board[r][c];
        if (piece && piece.startsWith(opponentColor)) {
          if (
            getRawMovesForPiece(r, c, piece, board).some(
              (move) => move.row === row && move.col === col
            )
          ) {
            return true;
          }
        }
      }
    }
    return false;
  }
  function getAllLegalMoves(board, color) {
    const allMoves = [];
    for (let r = 0; r < 8; r++) {
      for (let c = 0; c < 8; c++) {
        const piece = board[r][c];
        if (piece && piece.startsWith(color)) {
          const moves = getLegalMovesForPiece(r, c, piece, board);
          moves.forEach((move) => {
            allMoves.push({ from: { row: r, col: c }, to: move });
          });
        }
      }
    }
    return allMoves;
  }
  function hasAnyLegalMove(color, board) {
    return getAllLegalMoves(board, color).length > 0;
  }
  function isCheckmate(color, board) {
    return isKingInCheck(color, board) && !hasAnyLegalMove(color, board);
  }
  function isStalemate(color, board) {
    return !isKingInCheck(color, board) && !hasAnyLegalMove(color, board);
  }
  function updateCastlingRights(piece, from) {
    if (!piece) return;
    const color = piece[0];
    if (piece.endsWith("K")) castlingRights[color] = { k: false, q: false };
    else if (piece.endsWith("R")) {
      if (from.col === 0 && from.row === (color === "w" ? 7 : 0))
        castlingRights[color].q = false;
      if (from.col === 7 && from.row === (color === "w" ? 7 : 0))
        castlingRights[color].k = false;
    }
  }
  function handlePromotion(row, col) {
    if (gameMode === "ai" && currentPlayer !== playerColor) {
      boardState[row][col] = (playerColor === "w" ? "b" : "w") + "Q";
      finalizeMove();
      return;
    }
    const promotionModal = document.getElementById("promotion-modal");
    const promotionChoices = document.querySelector(".promotion-choices");
    promotionChoices.innerHTML = "";
    ["Q", "R", "B", "N"].forEach((p) => {
      const choiceEl = document.createElement("span");
      choiceEl.classList.add("promotion-piece");
      choiceEl.textContent = pieces[currentPlayer + p];
      choiceEl.dataset.piece = currentPlayer + p;
      choiceEl.onclick = () => {
        boardState[row][col] = choiceEl.dataset.piece;
        promotionModal.style.display = "none";
        finalizeMove();
      };
      promotionChoices.appendChild(choiceEl);
    });
    promotionModal.style.display = "flex";
  }

  function evaluateBoard(board) {
    let score = 0;
    for (let r = 0; r < 8; r++) {
      for (let c = 0; c < 8; c++) {
        const piece = board[r][c];
        if (piece) {
          const value = pieceValues[piece.substring(1)] || 0;
          score += piece.startsWith("w") ? value : -value;
        }
      }
    }
    return score;
  }
  function minimax(board, depth, isMaximizingPlayer, alpha, beta) {
    if (depth === 0) {
      return evaluateBoard(board);
    }
    const color = isMaximizingPlayer ? "w" : "b";
    const allMoves = getAllLegalMoves(board, color);
    if (allMoves.length === 0) {
      return evaluateBoard(board);
    }
    if (isMaximizingPlayer) {
      let maxEval = -Infinity;
      for (const move of allMoves) {
        const tempBoard = simulateMove(board, move);
        const evaluation = minimax(tempBoard, depth - 1, false, alpha, beta);
        maxEval = Math.max(maxEval, evaluation);
        alpha = Math.max(alpha, evaluation);
        if (beta <= alpha) break;
      }
      return maxEval;
    } else {
      let minEval = Infinity;
      for (const move of allMoves) {
        const tempBoard = simulateMove(board, move);
        const evaluation = minimax(tempBoard, depth - 1, true, alpha, beta);
        minEval = Math.min(minEval, evaluation);
        beta = Math.min(beta, evaluation);
        if (beta <= alpha) break;
      }
      return minEval;
    }
  }
  function findBestMove(board, color) {
    if (aiDifficulty === "easy") {
      const allMoves = getAllLegalMoves(board, color);
      return allMoves.length > 0
        ? allMoves[Math.floor(Math.random() * allMoves.length)]
        : null;
    }

    const allMoves = getAllLegalMoves(board, color);
    if (allMoves.length === 0) return null;

    // Cek dulu apakah ada langkah skakmat
    for (const move of allMoves) {
      const tempBoard = simulateMove(board, move);
      const opponentColor = color === "w" ? "b" : "w";
      if (isCheckmate(opponentColor, tempBoard)) {
        return move; // Langsung kembalikan langkah skakmat
      }
    }

    let bestScore = color === "w" ? -Infinity : Infinity;
    let bestMoves = [];

    for (const move of allMoves) {
      const tempBoard = simulateMove(board, move);
      let score;
      const depth = aiDifficulty === "hard" ? 3 : 2;
      const isMaximizing = color === "b";
      score = minimax(tempBoard, depth, isMaximizing, -Infinity, Infinity);

      if (color === "w") {
        if (score > bestScore) {
          bestScore = score;
          bestMoves = [move];
        } else if (score === bestScore) {
          bestMoves.push(move);
        }
      } else {
        if (score < bestScore) {
          bestScore = score;
          bestMoves = [move];
        } else if (score === bestScore) {
          bestMoves.push(move);
        }
      }
    }

    return bestMoves.length > 0
      ? bestMoves[Math.floor(Math.random() * bestMoves.length)]
      : null;
  }
  function makeAIMove() {
    const aiColor = playerColor === "w" ? "b" : "w";
    const bestMove = findBestMove(boardState, aiColor);
    if (bestMove) {
      // Jika delay di-set 0, langsung eksekusi tanpa setTimeout
      if (aiMoveDelay <= 0) {
        movePiece(bestMove.from, bestMove.to);
      } else {
        if (aiMoveTimeout) clearTimeout(aiMoveTimeout);
        aiMoveTimeout = setTimeout(() => {
          movePiece(bestMove.from, bestMove.to);
        }, aiMoveDelay);
      }
    }
  }

  function handleSquareClick(e) {
    if (isGameOver) return;

    const square = e.target.closest(".square");
    if (!square) return;

    let { row, col } = square.dataset;
    row = parseInt(row);
    col = parseInt(col);

    const piece = boardState[row][col];

    // Jika game mode adalah AI dan piece milik AI (berdasarkan playerColor),
    // hanya blokir jika sedang memilih bidak (bukan saat memindahkan)
    if (
      gameMode === "ai" &&
      piece &&
      piece[0] !== playerColor &&
      !selectedSquare
    ) {
      return; // Keluar dari fungsi, tidak biarkan pemain memilih bidak AI
    }

    if (selectedSquare) {
      const isLegalMove = legalMoves.some(
        (move) => move.row === row && move.col === col
      );
      if (isLegalMove) {
        movePiece(selectedSquare, { row, col });
      } else {
        selectedSquare = null;
        removeHighlights();
        // Periksa apakah bidak milik pemain yang sedang giliran
        if (piece && piece.startsWith(currentPlayer)) {
          selectPiece(row, col, piece);
        }
      }
    } else if (piece && piece.startsWith(currentPlayer)) {
      selectPiece(row, col, piece);
    }
  }
  function selectPiece(row, col, piece) {
    // Tambahkan pengecekan tambahan untuk mode AI
    if (gameMode === "ai" && piece[0] !== playerColor && !selectedSquare) {
      return; // Jangan biarkan memilih bidak AI saat tidak ada bidak yang dipilih
    }

    selectedSquare = { row, col };
    legalMoves = getLegalMovesForPiece(row, col, piece, boardState);
    highlightSquares();
  }
  function saveState() {
    moveHistory.push({
      board: JSON.parse(JSON.stringify(boardState)),
      player: currentPlayer,
      castling: JSON.parse(JSON.stringify(castlingRights)),
      enPassant: enPassantTarget,
      captured: JSON.parse(JSON.stringify(capturedPieces)),
      lastMove: JSON.parse(JSON.stringify(lastMove)),
    });
  }
  function undoMove() {
    if (isGameOver || moveHistory.length <= 1) {
      updateStatus("Tidak ada langkah untuk dibatalkan.");
      return;
    }

    // Hapus timeout AI yang mungkin masih aktif
    if (aiMoveTimeout) {
      clearTimeout(aiMoveTimeout);
      aiMoveTimeout = null;
    }

    // Selalu kembali ke state dimana giliran pemain manusia
    let stepsToUndo = 1;
    if (gameMode === "ai") {
      // Jika giliran AI sekarang, kita perlu undo 1 langkah (langkah AI)
      // Jika giliran pemain sekarang, kita perlu undo 2 langkah (langkah pemain + AI)
      stepsToUndo = currentPlayer !== playerColor ? 1 : 2;
    }

    // Pastikan kita tidak melebihi panjang history
    const actualSteps = Math.min(stepsToUndo, moveHistory.length - 1);
    if (actualSteps <= 0) {
      updateStatus("Tidak ada langkah untuk dibatalkan.");
      return;
    }

    let lastState;
    for (let i = 0; i < actualSteps; i++) {
      lastState = moveHistory.pop();
    }

    // Kembalikan ke state sebelumnya
    boardState = lastState.board;
    currentPlayer = lastState.player;
    castlingRights = lastState.castling;
    enPassantTarget = lastState.enPassant;
    capturedPieces = lastState.captured;
    lastMove = lastState.lastMove;

    isGameOver = false;
    selectedSquare = null;
    legalMoves = [];

    removeHighlights();
    renderBoard();
    renderCapturedPieces();

    // Dalam mode AI, pastikan currentPlayer adalah playerColor setelah undo
    if (gameMode === "ai") {
      currentPlayer = playerColor;
    }

    updateStatus(
      `Langkah dibatalkan. Giliran ${
        currentPlayer === "w" ? "Putih" : "Hitam"
      }.`
    );

    // Tidak perlu memanggil makeAIMove() di sini karena giliran harus kembali ke pemain
  }
  function finalizeMove() {
    currentPlayer = currentPlayer === "w" ? "b" : "w";
    selectedSquare = null;
    legalMoves = [];
    removeHighlights();
    renderBoard();
    renderCapturedPieces();
    saveGameState();

    const opponentColor = currentPlayer;
    if (isCheckmate(opponentColor, boardState)) {
      isGameOver = true;
      const winnerIsPlayer = gameMode === "ai" && opponentColor !== playerColor;
      if (winnerIsPlayer) {
        showGameOverPopup("Selamat!", "Anda memenangkan permainan.");
        playSound(sounds.win);
      } else {
        const winnerText = opponentColor === "w" ? "Hitam" : "Putih";
        showGameOverPopup("Skakmat!", `${winnerText} memenangkan permainan.`);
        playSound(sounds.lose);
      }
    } else if (isStalemate(opponentColor, boardState)) {
      isGameOver = true;
      showGameOverPopup(
        "Hasil Seri!",
        "Permainan berakhir dengan stalemate (Pat)."
      );
      playSound(sounds.draw);
    } else if (isKingInCheck(opponentColor, boardState)) {
      updateStatus(`${opponentColor === "w" ? "Putih" : "Hitam"} Jalan`);
      showCheckPopup();
    } else {
      updateStatus(`${opponentColor === "w" ? "Putih" : "Hitam"} Jalan`);
    }

    const aiColor = playerColor === "w" ? "b" : "w";
    if (!isGameOver && gameMode === "ai" && currentPlayer === aiColor) {
      // Nonaktifkan interaksi papan saat giliran AI
      boardElement.style.pointerEvents = "none";
      aiMoveTimeout = setTimeout(() => {
        makeAIMove();
        // Aktifkan kembali interaksi papan setelah AI selesai bergerak
        boardElement.style.pointerEvents = "auto";
      }, 500);
    }
  }
  function initGame(mode, isNewGame = true) {
    if (aiMoveTimeout) {
      clearTimeout(aiMoveTimeout);
      aiMoveTimeout = null;
    }
    boardElement.style.pointerEvents = "auto";
    // Jika bukan game baru, coba muat dari penyimpanan
    if (!isNewGame && loadGameState()) {
      gameMode = mode;
      renderBoard();
      renderCapturedPieces();
      startMenu.classList.add("hidden");
      gameContainer.classList.remove("hidden");
      levelSelectionModal.classList.add("hidden");
      gameOverModal.classList.add("hidden");

      if (isSoundOn) {
        backsound.currentTime = 0;
        backsound.play().catch((e) => {});
      }

      updateStatus(`${currentPlayer === "w" ? "Putih" : "Hitam"} Jalan`);
      if (gameMode === "ai" && currentPlayer !== playerColor) {
        aiMoveTimeout = setTimeout(makeAIMove, 1000);
      }
      return;
    }

    // Jika game baru atau tidak ada yang tersimpan
    gameMode = mode;
    boardState = [
      ["bR", "bN", "bB", "bQ", "bK", "bB", "bN", "bR"],
      ["bP", "bP", "bP", "bP", "bP", "bP", "bP", "bP"],
      [null, null, null, null, null, null, null, null],
      [null, null, null, null, null, null, null, null],
      [null, null, null, null, null, null, null, null],
      [null, null, null, null, null, null, null, null],
      ["wP", "wP", "wP", "wP", "wP", "wP", "wP", "wP"],
      ["wR", "wN", "wB", "wQ", "wK", "wB", "wN", "wR"],
    ];
    currentPlayer = "w";
    if (gameMode === "ai" && playerColor === "b") {
      currentPlayer = "w";
    }

    isGameOver = false;
    selectedSquare = null;
    legalMoves = [];
    moveHistory = [];
    enPassantTarget = null;
    lastMove = { from: null, to: null };
    castlingRights = { w: { k: true, q: true }, b: { k: true, q: true } };
    capturedPieces = { w: [], b: [] };

    // Simpan state awal ke history
    saveState();
    swapColorBtn.disabled = false;
    renderBoard();
    renderCapturedPieces();
    startMenu.classList.add("hidden");
    gameContainer.classList.remove("hidden");

    levelSelectionModal.classList.add("hidden");
    gameOverModal.classList.add("hidden");

    // Putar backsound jika suara aktif
    if (isSoundOn) {
      backsound.currentTime = 0;
      backsound.play().catch((e) => {});
    }

    updateStatus(`${currentPlayer === "w" ? "Putih" : "Hitam"} Jalan`);
    if (gameMode === "ai" && currentPlayer !== playerColor) {
      aiMoveTimeout = setTimeout(makeAIMove, 1000);
    }
  }
  function movePiece(from, to) {
    saveState();
    const pieceToMove = boardState[from.row][from.col];
    if (!pieceToMove) return;
    const capturedPiece = boardState[to.row][to.col];
    if (capturedPiece) capturedPieces[capturedPiece[0]].push(capturedPiece);
    if (
      pieceToMove.endsWith("P") &&
      to.row === enPassantTarget?.row &&
      to.col === enPassantTarget.col
    ) {
      const capturedPawnRow = currentPlayer === "w" ? to.row + 1 : to.row - 1;
      const enPassantCapturedPiece = boardState[capturedPawnRow][to.col];
      if (enPassantCapturedPiece)
        capturedPieces[enPassantCapturedPiece[0]].push(enPassantCapturedPiece);
      boardState[capturedPawnRow][to.col] = null;
    }
    enPassantTarget = null;
    if (pieceToMove.endsWith("P") && Math.abs(from.row - to.row) === 2) {
      enPassantTarget = { row: (from.row + to.row) / 2, col: from.col };
    }
    if (pieceToMove.endsWith("K") && Math.abs(from.col - to.col) === 2) {
      const rookCol = to.col > from.col ? 7 : 0;
      const newRookCol = to.col > from.col ? 5 : 3;
      boardState[from.row][newRookCol] = boardState[from.row][rookCol];
      boardState[from.row][rookCol] = null;
    }
    boardState[to.row][to.col] = pieceToMove;
    boardState[from.row][from.col] = null;
    updateCastlingRights(pieceToMove, from);
    lastMove = { from, to };
    playSound(sounds.move);
    if (pieceToMove.endsWith("P") && (to.row === 0 || to.row === 7)) {
      renderBoard();
      handlePromotion(to.row, to.col);
      return;
    }
    finalizeMove();
  }

  // =======================================================
  //  3. PENDAFTARAN EVENT LISTENERS
  // =======================================================

  document.addEventListener(
    "click",
    () => {
      if (!hasUserInteracted) {
        hasUserInteracted = true;
        // Coba putar backsound jika diperlukan
        if (isSoundOn && !gameContainer.classList.contains("hidden")) {
          backsound.currentTime = 0;
          backsound.play().catch((e) => {});
        }
      }
    },
    { once: true }
  );
  playVsPlayerBtn.addEventListener("click", () => initGame("player"));
  showAiLevelsBtn.addEventListener("click", () =>
    levelSelectionModal.classList.remove("hidden")
  );

  closeModalButtons.forEach((btn) => {
    btn.addEventListener("click", (e) => {
      const modalId = e.target.dataset.modalId;
      if (modalId) {
        document.getElementById(modalId).classList.add("hidden");
      } else {
        // Fallback jika tidak ada modalId
        levelSelectionModal.classList.add("hidden");
      }
    });
  });

  // Modifikasi event listener untuk tombol level AI
  aiLevelButtons.forEach((button) => {
    button.addEventListener("click", (e) => {
      aiDifficulty = e.target.dataset.level;
      switch (aiDifficulty) {
        case "easy":
          aiMoveDelay = 2000;
          break;
        case "medium":
          aiMoveDelay = 2000;
          break;
        case "hard":
          aiMoveDelay = 2000;
          break;
        default:
          aiMoveDelay = 2000;
      }
      levelSelectionModal.classList.add("hidden");

      // Putar backsound jika suara aktif
      if (isSoundOn) {
        backsound.currentTime = 0;
        backsound.play().catch((e) => {});
      }

      initGame("ai");
    });
  });
  playAgainBtn.addEventListener("click", () => {
    clearSavedGame(); // Hapus game yang tersimpan
    initGame(gameMode, true); // Mulai game baru
  });
  mainMenuBtn.addEventListener("click", () => {
    // Hapus timeout AI jika ada
    if (aiMoveTimeout) {
      clearTimeout(aiMoveTimeout);
      aiMoveTimeout = null;
    }

    // Hapus game state yang tersimpan
    clearSavedGame();

    // Tampilkan menu awal
    showStartMenu();
  });

  undoBtn.addEventListener("click", undoMove);
  themeBtn.addEventListener("click", toggleTheme);

  menuToggleBtn.addEventListener("click", (e) => {
    e.stopPropagation();
    gameMenu.classList.toggle("hidden");
  });

  menuHomeBtn.addEventListener("click", showStartMenu);

  menuResetBtn.addEventListener("click", () => {
    clearSavedGame(); // Hapus game yang tersimpan
    initGame(gameMode, true); // Mulai game baru
    gameMenu.classList.add("hidden");
  });

  menuSoundBtn.addEventListener("click", () => {
    isSoundOn = !isSoundOn;
    if (isSoundOn) {
      menuSoundBtn.innerHTML =
        '<i class="fa-solid fa-volume-high"></i> Suara: Nyala';
      if (!gameContainer.classList.contains("hidden")) {
        backsound.play().catch((e) => {});
      }
    } else {
      menuSoundBtn.innerHTML =
        '<i class="fa-solid fa-volume-xmark"></i> Suara: Mati';
      backsound.pause();
    }
  });

  swapColorBtn.addEventListener("click", () => {
    playerColor = playerColor === "w" ? "b" : "w";
    updateColorIndicator();

    if (!gameContainer.classList.contains("hidden")) {
      initGame(gameMode);
    }
  });
  boardElement.addEventListener("click", handleSquareClick);

  document.addEventListener("click", (e) => {
    if (
      !gameMenu.classList.contains("hidden") &&
      !gameMenu.contains(e.target) &&
      e.target !== menuToggleBtn
    ) {
      gameMenu.classList.add("hidden");
    }
  });

  // =======================================================
  //  4. MEMULAI APLIKASI
  // =======================================================
  setRandomBackground();
  showStartMenu();
});
