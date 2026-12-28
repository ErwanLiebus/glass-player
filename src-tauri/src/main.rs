// Empêche l'ouverture d'une console en plus de la fenêtre (version release sous Windows).
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use serde::Serialize;
use std::{
    collections::HashSet,
    fs::{self, File},
    io::{Read, Seek, SeekFrom},
    path::{Path, PathBuf},
    sync::{Mutex, MutexGuard, OnceLock},
    time::UNIX_EPOCH,
};
use tauri::{
    http::{header, Request, Response, StatusCode},
    AppHandle, Manager,
};
use tauri_plugin_dialog::DialogExt;

/// Dossiers explicitement choisis par l'utilisateur dans le sélecteur système.
/// Ils sont persistés côté natif : la page ne peut pas autoriser elle-même un
/// nouveau chemin en appelant simplement scan_folder("C:\\...").
static ROOTS: OnceLock<Mutex<Vec<PathBuf>>> = OnceLock::new();
static ROOTS_FILE: OnceLock<PathBuf> = OnceLock::new();
const MAX_ENTRIES: usize = 200_000;

fn roots() -> &'static Mutex<Vec<PathBuf>> {
    ROOTS.get_or_init(|| Mutex::new(Vec::new()))
}

fn lock_roots() -> MutexGuard<'static, Vec<PathBuf>> {
    roots().lock().unwrap_or_else(|e| e.into_inner())
}

fn persist_roots() {
    let Some(file) = ROOTS_FILE.get() else { return };
    if let Some(parent) = file.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let text = lock_roots()
        .iter()
        .map(|p| p.to_string_lossy().into_owned())
        .collect::<Vec<_>>()
        .join("\n");
    let _ = fs::write(file, text);
}

fn load_roots(app: &AppHandle) {
    if let Ok(dir) = app.path().app_data_dir() {
        let file = dir.join("allowed-folders.txt");
        let _ = ROOTS_FILE.set(file.clone());
        if let Ok(text) = fs::read_to_string(file) {
            let mut loaded = Vec::new();
            for line in text.lines() {
                if let Ok(path) = Path::new(line.trim()).canonicalize() {
                    if path.is_dir() && !loaded.contains(&path) {
                        loaded.push(path);
                    }
                }
            }
            *lock_roots() = loaded;
        }
    }
}

fn allow_picked(path: &Path) -> Option<PathBuf> {
    let canonical = path.canonicalize().ok()?;
    if !canonical.is_dir() {
        return None;
    }
    {
        let mut allowed = lock_roots();
        if !allowed.contains(&canonical) {
            allowed.push(canonical.clone());
        }
    }
    persist_roots();
    Some(canonical)
}

fn is_allowed(path: &Path) -> bool {
    lock_roots().iter().any(|root| path.starts_with(root))
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Entry {
    name: String,
    rel: String,
    path: String,
    size: u64,
    modified: u64,
    created: u64,
}

fn wanted(name: &str) -> bool {
    const EXT: &[&str] = &[
        "mp3", "flac", "wav", "ogg", "oga", "m4a", "aac", "opus", "wma", "mka", "aif", "aiff",
        "mp4", "m4v", "mkv", "webm", "mov", "avi",
        "jpg", "jpeg", "png", "webp", "gif", "avif", "bmp",
    ];
    Path::new(name)
        .extension()
        .and_then(|e| e.to_str())
        .map(|e| EXT.contains(&e.to_ascii_lowercase().as_str()))
        .unwrap_or(false)
}

fn millis(time: std::io::Result<std::time::SystemTime>) -> u64 {
    time.ok()
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

fn walk(
    root: &Path,
    dir: &Path,
    out: &mut Vec<Entry>,
    depth: usize,
    visited: &mut HashSet<PathBuf>,
) {
    if depth > 16 || out.len() >= MAX_ENTRIES {
        return;
    }
    let Ok(canonical_dir) = dir.canonicalize() else { return };
    if !canonical_dir.starts_with(root) || !visited.insert(canonical_dir) {
        return;
    }
    let Ok(read_dir) = fs::read_dir(dir) else { return };

    let mut entries: Vec<_> = read_dir.flatten().collect();
    entries.sort_by_key(|entry| entry.file_name().to_string_lossy().to_lowercase());

    for entry in entries {
        if out.len() >= MAX_ENTRIES {
            break;
        }
        let path = entry.path();
        let Ok(link_metadata) = entry.metadata() else { continue };
        // Ne jamais suivre un lien symbolique / une jonction Windows : cela
        // évite les boucles et les sorties silencieuses du dossier autorisé.
        if link_metadata.file_type().is_symlink() {
            continue;
        }
        if link_metadata.is_dir() {
            walk(root, &path, out, depth + 1, visited);
        } else if link_metadata.is_file() {
            let name = entry.file_name().to_string_lossy().into_owned();
            if !wanted(&name) {
                continue;
            }
            let rel = path
                .strip_prefix(root)
                .unwrap_or(&path)
                .to_string_lossy()
                .replace('\\', "/");
            out.push(Entry {
                name,
                rel,
                path: path.to_string_lossy().into_owned(),
                size: link_metadata.len(),
                modified: millis(link_metadata.modified()),
                created: millis(link_metadata.created()),
            });
        }
    }
}

/// Ouvre le sélecteur de dossier Windows. Seul ce chemin peut autoriser une racine.
#[tauri::command]
async fn pick_folder(app: AppHandle) -> Option<String> {
    let picked = tauri::async_runtime::spawn_blocking(move || {
        app.dialog().file().blocking_pick_folder()
    })
    .await
    .ok()??;
    let path = picked.into_path().ok()?;
    let canonical = allow_picked(&path)?;
    Some(canonical.to_string_lossy().into_owned())
}

/// Liste un dossier déjà autorisé par pick_folder (y compris après redémarrage).
#[tauri::command]
async fn scan_folder(path: String) -> Result<Vec<Entry>, String> {
    tauri::async_runtime::spawn_blocking(move || {
        let requested = PathBuf::from(&path);
        let canonical = requested
            .canonicalize()
            .map_err(|_| "Dossier introuvable".to_string())?;
        if !canonical.is_dir() {
            return Err("Dossier introuvable".into());
        }
        if !is_allowed(&canonical) {
            return Err("Dossier non autorisé : choisis-le avec le sélecteur".into());
        }
        let mut out = Vec::new();
        let mut visited = HashSet::new();
        walk(&canonical, &canonical, &mut out, 0, &mut visited);
        out.sort_by(|a, b| a.rel.to_lowercase().cmp(&b.rel.to_lowercase()));
        Ok(out)
    })
    .await
    .map_err(|_| "Analyse du dossier interrompue".to_string())?
}

/// Retire une racine précédemment autorisée.
#[tauri::command]
fn forget_folder(path: String) {
    let Ok(canonical) = Path::new(&path).canonicalize() else { return };
    {
        let mut allowed = lock_roots();
        allowed.retain(|root| root != &canonical);
    }
    persist_roots();
}

fn mime(path: &Path) -> &'static str {
    match path
        .extension()
        .and_then(|e| e.to_str())
        .map(|e| e.to_ascii_lowercase())
        .as_deref()
    {
        Some("mp3") => "audio/mpeg",
        Some("flac") => "audio/flac",
        Some("wav") => "audio/wav",
        Some("ogg") | Some("oga") | Some("opus") => "audio/ogg",
        Some("m4a") => "audio/mp4",
        Some("aac") => "audio/aac",
        Some("wma") => "audio/x-ms-wma",
        Some("mka") => "audio/x-matroska",
        Some("aif") | Some("aiff") => "audio/aiff",
        Some("mp4") | Some("m4v") => "video/mp4",
        Some("webm") => "video/webm",
        Some("mkv") => "video/x-matroska",
        Some("mov") => "video/quicktime",
        Some("avi") => "video/x-msvideo",
        Some("jpg") | Some("jpeg") => "image/jpeg",
        Some("png") => "image/png",
        Some("webp") => "image/webp",
        Some("gif") => "image/gif",
        Some("avif") => "image/avif",
        Some("bmp") => "image/bmp",
        _ => "application/octet-stream",
    }
}

enum RangeSpec {
    From(u64, Option<u64>),
    Suffix(u64),
}

fn parse_range(value: &str) -> Option<RangeSpec> {
    let range = value.strip_prefix("bytes=")?;
    if range.contains(',') {
        return None; // multi-range non pris en charge : réponse complète/chunk
    }
    let (start, end) = range.split_once('-')?;
    if start.is_empty() {
        let suffix: u64 = end.parse().ok()?;
        return (suffix > 0).then_some(RangeSpec::Suffix(suffix));
    }
    let start: u64 = start.parse().ok()?;
    let end = if end.is_empty() {
        None
    } else {
        Some(end.parse().ok()?)
    };
    Some(RangeSpec::From(start, end))
}

fn cors_origin(req: &Request<Vec<u8>>) -> &'static str {
    match req
        .headers()
        .get(header::ORIGIN)
        .and_then(|value| value.to_str().ok())
    {
        Some("https://tauri.localhost") => "https://tauri.localhost",
        Some("tauri://localhost") => "tauri://localhost",
        _ => "http://tauri.localhost",
    }
}

fn reply(req: &Request<Vec<u8>>, status: StatusCode) -> Response<Vec<u8>> {
    Response::builder()
        .status(status)
        .header("Access-Control-Allow-Origin", cors_origin(req))
        .header("Access-Control-Allow-Headers", "Range")
        .header("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
        .body(Vec::new())
        .unwrap()
}

fn range_not_satisfiable(req: &Request<Vec<u8>>, total: u64) -> Response<Vec<u8>> {
    Response::builder()
        .status(StatusCode::RANGE_NOT_SATISFIABLE)
        .header("Access-Control-Allow-Origin", cors_origin(req))
        .header(header::CONTENT_RANGE, format!("bytes */{total}"))
        .header(header::CONTENT_LENGTH, "0")
        .body(Vec::new())
        .unwrap()
}

/// Protocole « glass:// » : sert uniquement un fichier multimédia situé dans
/// un dossier choisi par l'utilisateur, avec Range et CORS restreint à l'app.
fn serve(req: &Request<Vec<u8>>) -> Response<Vec<u8>> {
    if req.method() == "OPTIONS" {
        return reply(req, StatusCode::NO_CONTENT);
    }
    if req.method() != "GET" && req.method() != "HEAD" {
        return reply(req, StatusCode::METHOD_NOT_ALLOWED);
    }

    let raw = req.uri().path().trim_start_matches('/');
    let Ok(decoded) = percent_encoding::percent_decode_str(raw).decode_utf8() else {
        return reply(req, StatusCode::BAD_REQUEST);
    };
    let Ok(path) = Path::new(decoded.as_ref()).canonicalize() else {
        return reply(req, StatusCode::NOT_FOUND);
    };
    if !is_allowed(&path) {
        return reply(req, StatusCode::FORBIDDEN);
    }
    let Ok(metadata) = fs::metadata(&path) else {
        return reply(req, StatusCode::NOT_FOUND);
    };
    let file_name = path.file_name().and_then(|name| name.to_str()).unwrap_or("");
    if !metadata.is_file() || !wanted(file_name) {
        return reply(req, StatusCode::FORBIDDEN);
    }

    let total = metadata.len();
    if total == 0 {
        return reply(req, StatusCode::NO_CONTENT);
    }
    let Ok(mut file) = File::open(&path) else {
        return reply(req, StatusCode::NOT_FOUND);
    };

    const CHUNK: u64 = 4 * 1024 * 1024;
    let range = req
        .headers()
        .get(header::RANGE)
        .and_then(|value| value.to_str().ok())
        .and_then(parse_range);

    let (start, requested_end, partial) = match range {
        Some(RangeSpec::From(start, end)) => {
            if start >= total || end.is_some_and(|end| end < start) {
                return range_not_satisfiable(req, total);
            }
            let end = end
                .unwrap_or(total - 1)
                .min(total - 1)
                .min(start + CHUNK - 1);
            (start, end, true)
        }
        Some(RangeSpec::Suffix(suffix)) => {
            let start = total.saturating_sub(suffix);
            let end = (total - 1).min(start + CHUNK - 1);
            (start, end, true)
        }
        None if total <= 32 * 1024 * 1024 => (0, total - 1, false),
        None => (0, CHUNK - 1, true),
    };

    if file.seek(SeekFrom::Start(start)).is_err() {
        return reply(req, StatusCode::INTERNAL_SERVER_ERROR);
    }
    let wanted_len = requested_end - start + 1;
    let mut buf = Vec::with_capacity(wanted_len as usize);
    if (&mut file).take(wanted_len).read_to_end(&mut buf).is_err() {
        return reply(req, StatusCode::INTERNAL_SERVER_ERROR);
    }
    if buf.is_empty() {
        return range_not_satisfiable(req, total);
    }
    // Le fichier a pu rétrécir entre metadata() et read() : annoncer la vérité.
    let end = start + buf.len() as u64 - 1;
    let content_length = buf.len();
    if req.method() == "HEAD" {
        buf.clear();
    }

    let mut builder = Response::builder()
        .status(if partial {
            StatusCode::PARTIAL_CONTENT
        } else {
            StatusCode::OK
        })
        .header(header::CONTENT_TYPE, mime(&path))
        .header(header::ACCEPT_RANGES, "bytes")
        .header(header::CONTENT_LENGTH, content_length.to_string())
        .header("Access-Control-Allow-Origin", cors_origin(req))
        .header(
            "Access-Control-Expose-Headers",
            "Content-Range, Content-Length, Accept-Ranges",
        );
    if partial {
        builder = builder.header(
            header::CONTENT_RANGE,
            format!("bytes {}-{}/{}", start, end, total),
        );
    }
    builder.body(buf).unwrap()
}

// Multi-instance : on n'ajoute volontairement PAS le plugin « single-instance ».
// Chaque lancement de glass-player.exe ouvre donc sa propre fenêtre, indépendante des autres.
fn main() {
    tauri::Builder::default()
        .setup(|app| {
            load_roots(app.handle());
            Ok(())
        })
        .plugin(tauri_plugin_dialog::init())
        .register_asynchronous_uri_scheme_protocol("glass", |_ctx, request, responder| {
            std::thread::spawn(move || responder.respond(serve(&request)));
        })
        .invoke_handler(tauri::generate_handler![
            pick_folder,
            scan_folder,
            forget_folder
        ])
        .run(tauri::generate_context!())
        .expect("erreur au lancement de Glass Player");
}
