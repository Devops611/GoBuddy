use argon2::password_hash::SaltString;
use argon2::{Argon2, PasswordHasher};
use rand::rngs::OsRng;
use std::io::Read;

/// Reads a password from stdin and prints an Argon2id PHC string.
/// The password never appears in argv, environment, or shell history.
fn main() {
    let mut password = String::new();
    std::io::stdin()
        .read_to_string(&mut password)
        .expect("failed to read password from stdin");
    let password = password.trim_end_matches(['\r', '\n']);
    let length = password.chars().count();
    if !(12..=1024).contains(&length) {
        eprintln!("password must be between 12 and 1024 characters");
        std::process::exit(2);
    }
    let salt = SaltString::generate(&mut OsRng);
    let hash = Argon2::default()
        .hash_password(password.as_bytes(), &salt)
        .expect("password hashing failed");
    println!("{hash}");
}
