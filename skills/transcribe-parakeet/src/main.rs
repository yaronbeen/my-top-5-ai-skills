use std::env;
use std::path::PathBuf;

use transcribe_rs::onnx::parakeet::{ParakeetModel, ParakeetParams, TimestampGranularity};
use transcribe_rs::onnx::Quantization;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args: Vec<String> = env::args().skip(1).collect();

    // Parse optional --granularity flag
    let granularity = parse_flag(&mut args, "--granularity").unwrap_or_else(|| "word".to_string());
    let timestamp_granularity = match granularity.as_str() {
        "token" => TimestampGranularity::Token,
        "word" => TimestampGranularity::Word,
        "segment" => TimestampGranularity::Segment,
        other => {
            eprintln!("Unknown granularity '{}', using 'word'", other);
            TimestampGranularity::Word
        }
    };

    let model_dir = PathBuf::from(args.first().ok_or("missing model dir")?);
    let audio_file = PathBuf::from(args.get(1).ok_or("missing audio file")?);

    let mut model = ParakeetModel::load(&model_dir, &Quantization::Int8)?;

    // Read WAV samples manually so we can use transcribe_with() for granularity control
    let samples = transcribe_rs::audio::read_wav_samples(&audio_file)?;
    let result = model.transcribe_with(
        &samples,
        &ParakeetParams {
            timestamp_granularity: Some(timestamp_granularity),
            ..Default::default()
        },
    )?;

    println!("{}", result.text.trim());
    println!("---SEGMENTS---");
    if let Some(segments) = result.segments {
        for segment in segments {
            println!(
                "{:.3}\t{:.3}\t{}",
                segment.start,
                segment.end,
                segment.text.trim()
            );
        }
    }

    Ok(())
}

/// Extract a `--flag value` pair from args, removing both from the vector.
fn parse_flag(args: &mut Vec<String>, flag: &str) -> Option<String> {
    if let Some(pos) = args.iter().position(|a| a == flag) {
        args.remove(pos); // remove the flag
        if pos < args.len() {
            return Some(args.remove(pos)); // remove and return the value
        }
    }
    None
}
