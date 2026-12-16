use axum::{
    Json,
    extract::{Path, State},
    http::{HeaderMap, StatusCode},
};
use serde::{Deserialize, Serialize};
use sqlx::PgPool;
use uuid::Uuid;

use crate::auth::{Error, error, internal, user_id};

#[derive(Serialize, sqlx::FromRow)]
pub struct FamilyEvent {
    id: Uuid,
    title: String,
    event_date: String,
    can_edit: bool,
}

#[derive(Deserialize)]
pub struct EventInput {
    title: String,
    event_date: String,
}

/// Validate calendar dates without converting them through a time zone.
pub fn valid_date(value: &str) -> bool {
    let parts: Vec<&str> = value.split('-').collect();
    if parts.len() != 3
        || parts[0].len() != 4
        || parts[1].len() != 2
        || parts[2].len() != 2
        || !parts
            .iter()
            .all(|part| part.bytes().all(|b| b.is_ascii_digit()))
    {
        return false;
    }
    let Ok(year) = parts[0].parse::<u32>() else {
        return false;
    };
    let Ok(month) = parts[1].parse::<u32>() else {
        return false;
    };
    let Ok(day) = parts[2].parse::<u32>() else {
        return false;
    };
    let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
    let days = match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 if leap => 29,
        2 => 28,
        _ => return false,
    };

    (1900..=2199).contains(&year) && (1..=days).contains(&day)
}

pub async fn list(pool: &PgPool, family: Uuid, user: Uuid) -> Result<Vec<FamilyEvent>, Error> {
    sqlx::query_as::<_, FamilyEvent>(
        r#"
        SELECT e.id, e.title, to_char(e.event_date, 'YYYY-MM-DD') AS event_date,
               (e.creator_id=$2 OR f.owner_id=$2) AS can_edit
        FROM family_events e
        JOIN families f ON f.id=e.family_id
        JOIN family_members m ON m.family_id=f.id AND m.user_id=$2
        WHERE e.family_id=$1
        ORDER BY e.event_date, e.id
        "#,
    )
    .bind(family)
    .bind(user)
    .fetch_all(pool)
    .await
    .map_err(|_| internal())
}

fn validate(input: &EventInput) -> Result<(), Error> {
    let length = input.title.trim().chars().count();
    if length == 0 || length > 100 || !valid_date(&input.event_date) {
        return Err(error(StatusCode::BAD_REQUEST, "invalid_event"));
    }
    Ok(())
}

pub async fn create(
    State(pool): State<PgPool>,
    Path(family): Path<Uuid>,
    headers: HeaderMap,
    Json(input): Json<EventInput>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    validate(&input)?;

    // Lock membership while creating so a concurrent removal cannot bypass it.
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    let member: Option<i32> = sqlx::query_scalar(
        "SELECT 1 FROM family_members WHERE family_id=$1 AND user_id=$2 FOR KEY SHARE",
    )
    .bind(family)
    .bind(user)
    .fetch_optional(&mut *tx)
    .await
    .map_err(|_| internal())?;
    if member.is_none() {
        return Err(error(StatusCode::FORBIDDEN, "forbidden"));
    }

    sqlx::query(
        "INSERT INTO family_events(id,family_id,creator_id,title,event_date)
         VALUES ($1,$2,$3,$4,CAST($5::text AS date))",
    )
    .bind(Uuid::new_v4())
    .bind(family)
    .bind(user)
    .bind(input.title.trim())
    .bind(&input.event_date)
    .execute(&mut *tx)
    .await
    .map_err(|_| internal())?;

    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::CREATED)
}

pub async fn update(
    State(pool): State<PgPool>,
    Path((family, event)): Path<(Uuid, Uuid)>,
    headers: HeaderMap,
    Json(input): Json<EventInput>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    validate(&input)?;
    let result = sqlx::query(
        r#"
        UPDATE family_events e SET title=$4, event_date=CAST($5::text AS date)
        FROM families f, family_members m
        WHERE e.family_id=$1 AND e.id=$2 AND f.id=e.family_id
          AND m.family_id=f.id AND m.user_id=$3
          AND (e.creator_id=$3 OR f.owner_id=$3)
        "#,
    )
    .bind(family)
    .bind(event)
    .bind(user)
    .bind(input.title.trim())
    .bind(&input.event_date)
    .execute(&pool)
    .await
    .map_err(|_| internal())?;

    if result.rows_affected() != 1 {
        return Err(error(StatusCode::FORBIDDEN, "forbidden"));
    }
    Ok(StatusCode::NO_CONTENT)
}

pub async fn remove(
    State(pool): State<PgPool>,
    Path((family, event)): Path<(Uuid, Uuid)>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let result = sqlx::query(
        r#"
        DELETE FROM family_events e USING families f, family_members m
        WHERE e.family_id=$1 AND e.id=$2 AND f.id=e.family_id
          AND m.family_id=f.id AND m.user_id=$3
          AND (e.creator_id=$3 OR f.owner_id=$3)
        "#,
    )
    .bind(family)
    .bind(event)
    .bind(user)
    .execute(&pool)
    .await
    .map_err(|_| internal())?;

    if result.rows_affected() != 1 {
        return Err(error(StatusCode::FORBIDDEN, "forbidden"));
    }
    Ok(StatusCode::NO_CONTENT)
}

#[cfg(test)]
mod tests {
    use super::valid_date;

    #[test]
    fn validates_leap_years_and_calendar_days() {
        assert!(valid_date("2000-02-29"));
        assert!(!valid_date("1900-02-29"));
        assert!(!valid_date("2026-04-31"));
        assert!(!valid_date("2026-1-01"));
        assert!(!valid_date("2026-00-01"));
    }
}
