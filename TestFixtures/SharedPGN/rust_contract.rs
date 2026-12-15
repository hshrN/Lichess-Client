use chess::Square;
use lichess_gpui::{Intent, Study, pgn};

include!("shared_pgn_cases.inc");

fn selected_moves(game: &mut Study) -> String {
    let mut moves = Vec::new();
    while let Some(m) = game.position().incoming {
        moves.push(m.to_string());
        game.dispatch(Intent::Back);
    }
    game.dispatch(Intent::Main);
    moves.reverse();
    moves.join(" ")
}

fn body(export: &str) -> String {
    export.split_once("\n\n").unwrap().1.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn assert_shape(export: &str, expected: &str, id: &str) {
    let headers = export.split_once("\n\n").unwrap().0;
    let score = expected.split_whitespace().last().unwrap();
    assert_eq!(
        headers,
        format!("[Event \"Local study\"]\n[Site \"?\"]\n[Date \"????.??.??\"]\n[Round \"?\"]\n[White \"?\"]\n[Black \"?\"]\n[Result \"{score}\"]"),
        "{id}",
    );
    assert_eq!(body(export), expected, "{id}");
    assert!(export.lines().all(|line| line.len() <= 79), "{id}");
}

#[test]
fn shared_fixture_table() {
    assert_eq!(CASES.len(), 27);
    let mut accepted = 0;
    let mut rejected = 0;
    for &(id, input, can_parse, expected, uci, placement) in CASES {
        if id == "kingside-metadata" {
            assert!(input.as_bytes().starts_with(&[0xef, 0xbb, 0xbf]));
            assert!(input.contains("\r\n"));
        }
        let parsed = pgn::parse(input);
        if !can_parse {
            assert!(parsed.is_err(), "{id}");
            rejected += 1;
            continue;
        }
        accepted += 1;
        let mut study = parsed.unwrap_or_else(|e| panic!("{id}: {e}"));
        assert_eq!(selected_moves(&mut study.game), uci, "{id}");
        assert_eq!(study.game.position().board.to_string().split_whitespace().next(), Some(placement), "{id}");
        let export = pgn::export_line(&study.game, Some(study.result)).unwrap();
        assert_shape(&export, expected, id);
        let mut restored = pgn::parse(&export).unwrap();
        assert_eq!(selected_moves(&mut restored.game), uci, "{id}");
        assert_eq!(restored.game.position().board, study.game.position().board, "{id}");
        assert_eq!(pgn::export_line(&restored.game, Some(restored.result)).unwrap(), export, "{id}");
    }
    assert_eq!((accepted, rejected), (12, 15));
    println!("27 PGN fixtures: {accepted} accepted and round-tripped, {rejected} rejected as expected");
}

fn choose(game: &mut Study, uci: &str) {
    game.dispatch(Intent::Tap(uci[..2].parse::<Square>().unwrap()));
    game.dispatch(Intent::Tap(uci[2..4].parse::<Square>().unwrap()));
}

#[test]
fn shared_selected_branches_preserve_recorded_outcome() {
    let [id, before, alternate_uci, alternate, mate_uci, terminal] = BRANCH;
    let fixture = CASES.iter().find(|row| row.0 == id).unwrap();
    let imported = pgn::parse(fixture.1).unwrap();
    let mut study = imported.game;
    let score = Some(imported.result);
    let main = pgn::export_line(&study, score).unwrap();
    study.dispatch(Intent::Back);
    assert_shape(&pgn::export_line(&study, score).unwrap(), before, id);
    choose(&mut study, alternate_uci);
    let alternate_line = pgn::export_line(&study, score).unwrap();
    assert_shape(&alternate_line, alternate, id);
    assert!(pgn::parse(&alternate_line).is_err());
    study.dispatch(Intent::Back);
    choose(&mut study, mate_uci);
    let mate = pgn::export_line(&study, score).unwrap();
    assert_shape(&mate, terminal, id);
    assert_eq!(pgn::parse(&mate).unwrap().game.position().incoming.unwrap().to_string(), mate_uci);
    study.dispatch(Intent::Main);
    assert_eq!(pgn::export_line(&study, score).unwrap(), main);
}

#[test]
fn shared_byte_and_ply_limits() {
    let moves = "Nf3 Nf6 Ng1 Ng8 ".repeat(256);
    let full = pgn::parse(&format!("{moves}1/2-1/2")).unwrap();
    assert_eq!(full.game.position().ply, 1024);
    let exported = pgn::export_line(&full.game, Some(full.result)).unwrap();
    assert!(exported.lines().all(|line| line.len() <= 79));
    assert!(pgn::parse(&format!("{moves}Nf3 1/2-1/2")).is_err());
    let short = "1. e4 e5 1-0";
    let exactly = format!("{short}{}", " ".repeat(131072-short.len()));
    assert_eq!(pgn::parse(&exactly).unwrap().game.position().ply, 2);
    assert!(pgn::parse(&(exactly+" ")).is_err());
}
