use std::{env, fs, path::PathBuf};

fn check_release_gif_key() -> Result<(), Box<dyn std::error::Error>> {
    println!("cargo:rerun-if-env-changed=EXACT_UPDATE_TRUST");
    if env::var("EXACT_UPDATE_TRUST").as_deref() != Ok("production") {
        return Ok(());
    }
    // use the module that will ship, including when exact baked it before cargo.
    let baked = env::var_os("EXACT_BAKED");
    let dir = baked.clone().unwrap_or_else(|| env::var_os("OUT_DIR").unwrap());
    let receipt = PathBuf::from(dir).join("app.module.json");
    if baked.is_some() {
        println!("cargo:rerun-if-changed={}", receipt.display());
    }
    let module: serde_json::Value = serde_json::from_slice(&fs::read(receipt)?)?;
    let key = &module["env"]["KLIPY_KEY"];
    // newer exact revisions record the byte length instead of the value.
    let configured = match key["value"].as_str() {
        Some(value) => !value.trim().is_empty(),
        None => key["length"].as_u64().is_some_and(|length| length > 0),
    };
    if !configured {
        return Err("Mux release has no KLIPY_KEY for GIF search. Configure apps/multiplexer/.env.local in this checkout or run scripts/setup-klipy-key.sh, then rebuild.".into());
    }
    Ok(())
}

fn main() {
    let platform = match std::env::var("CARGO_CFG_TARGET_OS").as_deref() {
        // tvOS and watchOS reuse the manifest's iOS policy, including interpreted Rust updates.
        Ok("ios" | "tvos" | "watchos") => "ios",
        _ => "macos",
    };
    exact_js_bake::build(std::path::Path::new(".."), platform).unwrap_or_else(|error| {
        // What the bake found (tsc's and the compiler's diagnostics), as it is: no panic around it.
        eprintln!("{error}");
        std::process::exit(1);
    });
    if let Err(error) = check_release_gif_key() {
        eprintln!("{error}");
        std::process::exit(1);
    }
}
