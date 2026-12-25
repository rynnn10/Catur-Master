class_name Chess
extends RefCounted
# Aturan catur + AI, tanpa node. Petak = baris*8+kolom, baris 0 = rank 8.
# Langkah = asal | tujuan<<6 | promosi<<12 (sama dengan aplikasi Java dan server mabar).

const P := 1
const N := 2
const B := 3
const R := 4
const Q := 5
const K := 6 # positif putih, negatif hitam

const PLAYING := 0
const MATE := 1
const STALEMATE := 2
const MATERIAL := 3
const FIFTY := 4
const REPETITION := 5

const VALUE := [0, 100, 320, 330, 500, 900, 0]
const LEVELS := 6

static var _knight: Array = []
static var _king: Array = []
static var _rays: Array = [] # [petak][8 arah] -> PackedInt32Array; arah 0-3 lurus, 4-7 diagonal

var board := PackedInt32Array()
var turn := 1
var castle := 15 # 1 WK, 2 WQ, 4 BK, 8 BQ
var ep := -1
var half := 0
var kings := [60, 4] # [putih, hitam]


static func _static_init() -> void:
	var lines := [[-1, 0], [1, 0], [0, -1], [0, 1], [-1, -1], [-1, 1], [1, -1], [1, 1]]
	var jumps := [[-2, -1], [-2, 1], [-1, -2], [-1, 2], [1, -2], [1, 2], [2, -1], [2, 1]]
	for sq in 64:
		@warning_ignore("integer_division")
		var r := sq / 8
		var c := sq % 8
		var knight := PackedInt32Array()
		var king := PackedInt32Array()
		var rays: Array = []
		for d in jumps:
			if _on(r + d[0], c + d[1]):
				knight.append((r + d[0]) * 8 + c + d[1])
		for d in lines:
			if _on(r + d[0], c + d[1]):
				king.append((r + d[0]) * 8 + c + d[1])
			var ray := PackedInt32Array()
			var y: int = r + d[0]
			var x: int = c + d[1]
			while _on(y, x):
				ray.append(y * 8 + x)
				y += d[0]
				x += d[1]
			rays.append(ray)
		_knight.append(knight)
		_king.append(king)
		_rays.append(rays)


static func _on(r: int, c: int) -> bool:
	return r >= 0 and r < 8 and c >= 0 and c < 8


static func move(from: int, to: int, promo := 0) -> int:
	return from | to << 6 | promo << 12


static func from_of(m: int) -> int:
	return m & 63


static func to_of(m: int) -> int:
	return (m >> 6) & 63


static func promo_of(m: int) -> int:
	return m >> 12


static func start() -> Chess:
	return fen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq")


static func fen(text: String) -> Chess:
	var s := Chess.new()
	var part := text.split(" ")
	s.board.resize(64)
	var sq := 0
	for ch in part[0]:
		if ch == "/":
			continue
		if ch.is_valid_int():
			sq += int(ch)
			continue
		var type := "PNBRQK".find(ch.to_upper()) + 1
		s.board[sq] = type if ch == ch.to_upper() else -type
		if type == K:
			s.kings[0 if ch == "K" else 1] = sq
		sq += 1
	s.turn = 1 if part[1] == "w" else -1
	s.castle = 0
	for i in 4:
		if part[2].contains("KQkq"[i]):
			s.castle |= 1 << i
	return s


func copy() -> Chess:
	var s := Chess.new()
	s.board = board.duplicate()
	s.turn = turn
	s.castle = castle
	s.ep = ep
	s.half = half
	s.kings = kings.duplicate()
	return s


func attacked(sq: int, by: int) -> bool:
	@warning_ignore("integer_division")
	var r := sq / 8 + by # pion penyerang ada satu baris di belakang arah jalannya
	var c := sq % 8
	if r >= 0 and r < 8:
		if c > 0 and board[r * 8 + c - 1] == by * P:
			return true
		if c < 7 and board[r * 8 + c + 1] == by * P:
			return true
	for t in _knight[sq]:
		if board[t] == by * N:
			return true
	for t in _king[sq]:
		if board[t] == by * K:
			return true
	var rays: Array = _rays[sq]
	for d in 8:
		for t in rays[d]:
			var p := board[t]
			if p == 0:
				continue
			p *= by
			if p == Q or p == (R if d < 4 else B):
				return true
			break
	return false


func in_check(color := 0) -> bool:
	var who := turn if color == 0 else color
	return attacked(kings[0 if who == 1 else 1], -who)


func _pawn(from: int, to: int, out: PackedInt32Array) -> void:
	if to < 8 or to >= 56:
		for p in [Q, R, B, N]:
			out.append(move(from, to, p))
	else:
		out.append(from | to << 6)


func _pseudo(from: int, out: PackedInt32Array) -> void:
	var piece := board[from]
	var color := 1 if piece > 0 else -1
	var type := absi(piece)
	if type == P:
		@warning_ignore("integer_division")
		var r := from / 8
		var c := from % 8
		var y := r - color
		if y < 0 or y > 7:
			return
		if board[y * 8 + c] == 0:
			_pawn(from, y * 8 + c, out)
			if r == (6 if color == 1 else 1) and board[(r - 2 * color) * 8 + c] == 0:
				out.append(from | ((r - 2 * color) * 8 + c) << 6)
		for x in [c - 1, c + 1]:
			if x < 0 or x > 7:
				continue
			var to: int = y * 8 + x
			if board[to] * color < 0 or (to == ep and color == turn):
				_pawn(from, to, out)
		return
	if type == N or type == K:
		for to in (_knight if type == N else _king)[from]:
			if board[to] * color <= 0:
				out.append(from | to << 6)
		if type == K:
			var home := 60 if color == 1 else 4
			if from == home and not attacked(home, -color):
				var bits := castle if color == 1 else castle >> 2
				if bits & 1 and board[home + 3] == color * R and board[home + 1] == 0 and board[home + 2] == 0 and not attacked(home + 1, -color):
					out.append(from | (home + 2) << 6)
				if bits & 2 and board[home - 4] == color * R and board[home - 1] == 0 and board[home - 2] == 0 and board[home - 3] == 0 and not attacked(home - 1, -color):
					out.append(from | (home - 2) << 6)
		return
	var rays: Array = _rays[from]
	var first := 4 if type == B else 0
	var last := 4 if type == R else 8
	for d in range(first, last):
		for to in rays[d]:
			var target := board[to]
			if target * color <= 0:
				out.append(from | to << 6)
			if target != 0:
				break


# Petak bidak yang dimakan langkah ini, atau -1.
func capture_square(m: int) -> int:
	var from := m & 63
	var to := (m >> 6) & 63
	if board[to] != 0:
		return to
	if absi(board[from]) == P and from % 8 != to % 8:
		@warning_ignore("integer_division")
		return from / 8 * 8 + to % 8 # en passant
	return -1


# Jalankan di tempat; hasilnya dipakai unmake().
func make(m: int) -> Array:
	var from := m & 63
	var to := (m >> 6) & 63
	var piece := board[from]
	var type := absi(piece)
	var taken := capture_square(m)
	var undo := [from, to, piece, taken, 0 if taken < 0 else board[taken], castle, ep, half]
	if taken >= 0:
		board[taken] = 0
	if type == K:
		kings[0 if piece > 0 else 1] = to
		if absi(to - from) == 2:
			var rook_from := from + 3 if to > from else from - 4
			@warning_ignore("integer_division")
			board[(from + to) / 2] = board[rook_from]
			board[rook_from] = 0
		castle &= ~3 if piece > 0 else ~12
	var promo := m >> 12
	board[to] = signi(piece) * promo if promo else piece
	board[from] = 0
	for sq in [from, to]: # benteng pindah atau dimakan
		if sq == 63:
			castle &= ~1
		elif sq == 56:
			castle &= ~2
		elif sq == 7:
			castle &= ~4
		elif sq == 0:
			castle &= ~8
	@warning_ignore("integer_division")
	ep = (from + to) / 2 if type == P and absi(to - from) == 16 else -1
	half = 0 if type == P or taken >= 0 else half + 1
	turn = -turn
	return undo


func unmake(undo: Array) -> void:
	var from: int = undo[0]
	var to: int = undo[1]
	var piece: int = undo[2]
	turn = -turn
	castle = undo[5]
	ep = undo[6]
	half = undo[7]
	board[from] = piece
	board[to] = 0
	if undo[3] >= 0:
		board[undo[3]] = undo[4]
	if absi(piece) == K:
		kings[0 if piece > 0 else 1] = from
		if absi(to - from) == 2:
			var rook_from := from + 3 if to > from else from - 4
			@warning_ignore("integer_division")
			var middle := (from + to) / 2
			board[rook_from] = board[middle]
			board[middle] = 0


func after(m: int) -> Chess:
	var s := copy()
	s.make(m)
	return s


func _filter(moves: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var mover := turn
	for m in moves:
		var u := make(m)
		if not in_check(mover):
			out.append(m)
		unmake(u)
	return out


func legal(from: int) -> PackedInt32Array:
	var moves := PackedInt32Array()
	if board[from] * turn > 0:
		_pseudo(from, moves)
	return _filter(moves)


func all_legal() -> PackedInt32Array:
	var moves := PackedInt32Array()
	for i in 64:
		if board[i] * turn > 0:
			_pseudo(i, moves)
	return _filter(moves)


func result() -> int:
	if all_legal().is_empty():
		return MATE if in_check() else STALEMATE
	var others := 0
	var minor := 0
	for p in board:
		var t := absi(p)
		if t != 0 and t != K:
			others += 1
		if t == N or t == B:
			minor += 1
	if others == 0 or (others == 1 and minor == 1):
		return MATERIAL
	return FIFTY if half >= 100 else PLAYING


func key() -> String:
	return "%s%d,%d,%d" % [board, turn, castle, ep]


# ---------- AI: negamax + alpha-beta ----------
func evaluate() -> int:
	var score := 0
	for i in 64:
		var p := board[i]
		if p == 0:
			continue
		var t := absi(p)
		@warning_ignore("integer_division")
		var r := i / 8
		var c := i % 8
		@warning_ignore("integer_division")
		var center := 7 - (absi(2 * r - 7) + absi(2 * c - 7)) / 2
		var v: int = VALUE[t]
		if t == P:
			v += (6 - r if p > 0 else r - 1) * 8 + center * 2
		elif t == N or t == B:
			v += center * 6
		elif t == K:
			v -= center * 4
		score += v if p * turn > 0 else -v
	return score


func _gain(m: int) -> int:
	var victim := absi(board[(m >> 6) & 63])
	return 0 if victim == 0 else 10000 + 10 * VALUE[victim] - VALUE[absi(board[m & 63])]


# Langkah belum disaring (bisa membiarkan raja diserang); urut: makan terbaik dulu.
func _candidates(captures_only: bool) -> Array:
	var moves := PackedInt32Array()
	for i in 64:
		if board[i] * turn > 0:
			_pseudo(i, moves)
	var takes: Array = []
	var quiet: Array = []
	for m in moves:
		var gain := _gain(m)
		if gain > 0:
			takes.append(gain << 20 | m)
		elif not captures_only:
			quiet.append(m)
	takes.sort()
	takes.reverse()
	for k in takes.size():
		takes[k] &= 0xFFFFF
	takes.append_array(quiet)
	return takes


func _quiet(alpha: int, beta: int, ply: int) -> int:
	var stand := evaluate()
	if stand >= beta:
		return beta
	alpha = maxi(alpha, stand)
	if ply >= 4:
		return alpha
	for m in _candidates(true):
		if stand + VALUE[absi(board[(m >> 6) & 63])] + 200 < alpha:
			continue # sekalipun dimakan gratis tidak cukup
		var mover := turn
		var u := make(m)
		if in_check(mover):
			unmake(u)
			continue
		var score := -_quiet(-beta, -alpha, ply + 1)
		unmake(u)
		if score >= beta:
			return beta
		alpha = maxi(alpha, score)
	return alpha


func _search(depth: int, alpha: int, beta: int, settle: bool) -> int:
	if depth == 0:
		return _quiet(alpha, beta, 0) if settle else evaluate()
	var any := false
	for m in _candidates(false):
		var mover := turn
		var u := make(m)
		if in_check(mover):
			unmake(u)
			continue
		any = true
		var score := -_search(depth - 1, -beta, -alpha, settle)
		unmake(u)
		if score >= beta:
			return beta
		alpha = maxi(alpha, score)
	if not any:
		return -100000 - depth if in_check() else 0
	return alpha


# level 0 pemula (acak) .. 5 grandmaster. -1 bila tak ada langkah. Panggil pada salinan bila di thread.
func best_move(level: int) -> int:
	var search := start_search(level)
	while not step_search(search):
		pass
	return -1 if search.picks.is_empty() else search.picks.pick_random()


# Pencarian dipecah per langkah awal supaya di browser (tanpa thread) layar tetap bergerak.
func start_search(level: int) -> Dictionary:
	var moves: Array = Array(all_legal())
	moves.sort_custom(func(a, b): return _gain(a) > _gain(b))
	var search := {"moves": moves, "next": 0, "best": -1000000, "picks": [], "depth": 0, "settle": false}
	if moves.is_empty():
		return search
	if level == 0 or (level == 1 and randi() % 100 < 35):
		search.picks = [moves.pick_random()]
		search.next = moves.size()
		return search
	# ponytail: kedalaman dibatasi 3 karena GDScript; pindah ke GDExtension kalau mau lebih kuat
	search.depth = mini(level, 3)
	search.settle = level == 5 or (level == 4 and board.count(0) > 40) # master: tenangkan hanya di akhir permainan
	return search


# nilai satu langkah awal; true bila semua sudah dinilai
func step_search(search: Dictionary) -> bool:
	if search.next >= search.moves.size():
		return true
	var m: int = search.moves[search.next]
	search.next += 1
	var u := make(m)
	var score := -_search(search.depth - 1, -1000000, -(search.best - 1), search.settle)
	unmake(u)
	if score > search.best:
		search.best = score
		search.picks = [m]
	elif score == search.best:
		search.picks.append(m)
	return search.next >= search.moves.size()
