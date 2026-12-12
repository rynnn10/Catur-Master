extends SceneTree
# godot --headless --path godot --script tests.gd   (harus "GAGAL: 0")

var failed := 0


func check(ok: bool, name: String) -> void:
	if not ok:
		failed += 1
		print("GAGAL: ", name)


func perft(s: Chess, depth: int) -> int:
	var moves := s.all_legal()
	if depth == 1:
		return moves.size()
	var n := 0
	for m in moves:
		var u := s.make(m)
		n += perft(s, depth - 1)
		s.unmake(u)
	return n


func _init() -> void:
	# angka perft standar membuktikan rokade, en passant, promosi, pin, dan unmake benar
	check(perft(Chess.start(), 4) == 197281, "awal")
	check(perft(Chess.fen("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq"), 3) == 97862, "kiwipete")
	check(perft(Chess.fen("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w -"), 4) == 43238, "en passant")
	check(perft(Chess.fen("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq"), 3) == 9467, "promosi")
	var mate := Chess.fen("6k1/5ppp/8/8/8/8/5PPP/R5K1 w -")
	for level in range(2, Chess.LEVELS):
		check(mate.after(mate.best_move(level)).result() == Chess.MATE, "AI skakmat level %d" % level)
	check(Chess.fen("7k/5Q2/6K1/8/8/8/8/8 b -").result() == Chess.STALEMATE, "pat")
	var middle := Chess.fen("r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/2N2N2/PPPP1PPP/R1BQK2R w KQkq")
	var before := middle.key()
	for level in Chess.LEVELS:
		var t := Time.get_ticks_msec()
		check(middle.best_move(level) >= 0, "level %d" % level)
		print("level %d: %d ms" % [level, Time.get_ticks_msec() - t])
	check(middle.key() == before, "AI mengubah posisi")
	print("GAGAL: ", failed)
	quit(1 if failed else 0)
