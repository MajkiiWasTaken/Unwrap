use std::io::Cursor;

use axum::{
    Json,
    body::Bytes,
    extract::{Path, State},
    http::{HeaderMap, StatusCode},
    response::IntoResponse,
};
use serde::Deserialize;
use sqlx::PgPool;
use uuid::Uuid;

use crate::auth::{Error, User, error, internal, user_id};

pub const MAX_AVATAR_BYTES: usize = 512 * 1024;

#[derive(Deserialize)]
pub struct ProfileInput {
    display_name: String,
    bio: String,
    // Omitted by older clients; an empty string explicitly removes the date.
    birthday: Option<String>,
}

fn invalid_profile() -> Error {
    error(StatusCode::BAD_REQUEST, "invalid_profile")
}

fn invalid_avatar() -> Error {
    error(StatusCode::BAD_REQUEST, "invalid_avatar")
}

pub async fn update(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<ProfileInput>,
) -> Result<Json<User>, Error> {
    let user = user_id(&pool, &headers).await?;
    let name = input.display_name.trim();
    let bio = input.bio.trim();
    if name.is_empty() || name.chars().count() > 80 || bio.chars().count() > 160 {
        return Err(invalid_profile());
    }

    if let Some(value) = &input.birthday {
        if !value.is_empty() && !crate::events::valid_date(&format!("2000-{value}")) {
            return Err(invalid_profile());
        }
    }

    let updated = sqlx::query_as::<_, User>(
        "UPDATE users SET display_name = $2, bio = $3,
         birthday = CASE WHEN $4::text IS NULL THEN birthday ELSE NULLIF($4, '') END
         WHERE id = $1
         RETURNING id, email, display_name, bio, avatar_version, birthday,
                   (email_verified_at IS NOT NULL) AS email_verified",
    )
    .bind(user)
    .bind(name)
    .bind(bio)
    .bind(input.birthday)
    .fetch_one(&pool)
    .await
    .map_err(|_| internal())?;

    Ok(Json(updated))
}

/// Validate and re-encode the JPEG on the server to discard embedded metadata.
fn clean_avatar(bytes: &[u8]) -> Result<Vec<u8>, ()> {
    if bytes.is_empty() || bytes.len() > MAX_AVATAR_BYTES {
        return Err(());
    }

    let mut reader = image::ImageReader::with_format(Cursor::new(bytes), image::ImageFormat::Jpeg);
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(512);
    limits.max_image_height = Some(512);
    limits.max_alloc = Some(8 * 1024 * 1024);
    reader.limits(limits);

    let image = reader.decode().map_err(|_| ())?;
    let mut encoded = Cursor::new(Vec::new());
    image
        .write_to(&mut encoded, image::ImageFormat::Jpeg)
        .map_err(|_| ())?;
    let result = encoded.into_inner();
    if result.len() > MAX_AVATAR_BYTES {
        return Err(());
    }
    Ok(result)
}

pub async fn upload_avatar(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    bytes: Bytes,
) -> Result<Json<User>, Error> {
    let user = user_id(&pool, &headers).await?;
    let bytes = tokio::task::spawn_blocking(move || clean_avatar(&bytes))
        .await
        .map_err(|_| internal())?
        .map_err(|_| invalid_avatar())?;

    let updated = sqlx::query_as::<_, User>(
        "UPDATE users SET avatar_jpeg = $2, avatar_version = $3 WHERE id = $1
         RETURNING id, email, display_name, bio, avatar_version, birthday,
                   (email_verified_at IS NOT NULL) AS email_verified",
    )
    .bind(user)
    .bind(bytes)
    .bind(Uuid::new_v4())
    .fetch_one(&pool)
    .await
    .map_err(|_| internal())?;

    Ok(Json(updated))
}

pub async fn remove_avatar(
    State(pool): State<PgPool>,
    headers: HeaderMap,
) -> Result<Json<User>, Error> {
    let user = user_id(&pool, &headers).await?;
    let updated = sqlx::query_as::<_, User>(
        "UPDATE users SET avatar_jpeg = NULL, avatar_version = NULL WHERE id = $1
         RETURNING id, email, display_name, bio, avatar_version, birthday,
                   (email_verified_at IS NOT NULL) AS email_verified",
    )
    .bind(user)
    .fetch_one(&pool)
    .await
    .map_err(|_| internal())?;
    Ok(Json(updated))
}

/// Avatar access is limited to the owner or users sharing a current family.
pub async fn avatar(
    State(pool): State<PgPool>,
    Path(target): Path<Uuid>,
    headers: HeaderMap,
) -> Result<impl IntoResponse, Error> {
    let user = user_id(&pool, &headers).await?;
    let bytes: Vec<u8> = sqlx::query_scalar(
        "SELECT avatar_jpeg FROM users WHERE id = $2 AND avatar_jpeg IS NOT NULL
         AND (id = $1 OR EXISTS (
             SELECT 1 FROM family_members viewer
             JOIN family_members member ON member.family_id = viewer.family_id
             WHERE viewer.user_id = $1 AND member.user_id = $2
         ))",
    )
    .bind(user)
    .bind(target)
    .fetch_optional(&pool)
    .await
    .map_err(|_| internal())?
    .ok_or_else(|| error(StatusCode::NOT_FOUND, "avatar_not_found"))?;

    Ok((
        [
            ("content-type", "image/jpeg"),
            ("cache-control", "private, no-store"),
            ("x-content-type-options", "nosniff"),
        ],
        bytes,
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn avatar_rejects_non_images_and_oversized_input() {
        assert!(clean_avatar(b"not an image").is_err());
        assert!(clean_avatar(&vec![0; MAX_AVATAR_BYTES + 1]).is_err());
        let image = image::DynamicImage::new_rgb8(32, 32);
        let mut bytes = Cursor::new(Vec::new());
        image
            .write_to(&mut bytes, image::ImageFormat::Jpeg)
            .unwrap();
        assert!(clean_avatar(&bytes.into_inner()).is_ok());
    }
}
