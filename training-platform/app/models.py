from __future__ import annotations

from datetime import date, datetime
from typing import Optional

from sqlalchemy import (
    Boolean,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    String,
    Text,
    UniqueConstraint,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from .db import Base


class User(Base):
    __tablename__ = "users"

    id: Mapped[int] = mapped_column(primary_key=True)
    email: Mapped[Optional[str]] = mapped_column(String(255), unique=True, index=True, nullable=True)
    phone: Mapped[Optional[str]] = mapped_column(String(32), unique=True, index=True, nullable=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    # Legacy: full birth date from accounts created before consent 1.1.
    # New sign-ups store only the birth year (privacy notice promise).
    birth_date: Mapped[Optional[date]] = mapped_column(Date, nullable=True)
    birth_year: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    # CC-BY-4.0 consent is required at sign-up.
    consent_ccby: Mapped[bool] = mapped_column(Boolean, default=False)
    # Parental consent, required when the volunteer is a minor.
    consent_parental: Mapped[bool] = mapped_column(Boolean, default=False)
    consent_version: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    consent_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    is_admin: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime,
        server_default=func.current_timestamp(),
        onupdate=func.current_timestamp(),
    )


class Recording(Base):
    __tablename__ = "recordings"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)

    surah: Mapped[int] = mapped_column(Integer)
    ayah: Mapped[int] = mapped_column(Integer)
    ayah_end: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)

    # Relative path under settings.media_dir (never under the web root).
    audio_path: Mapped[str] = mapped_column(String(512))
    audio_duration_ms: Mapped[int] = mapped_column(Integer)
    audio_format: Mapped[str] = mapped_column(String(16), default="wav")

    # Speaker / environment metadata for ASR quality.
    gender: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    age_bracket: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    dialect: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    native_language: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    environment: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    speed: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)

    # pending -> accepted | rejected | flagged (phase 3/4).
    status: Mapped[str] = mapped_column(String(16), default="pending")

    # Mistake annotations (see app/annotations.py for the state machine).
    # none | pending_review | reviewed. Nullable: older rows mean "none".
    annotation_status: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    # True when the authoritative annotation version lists >= 1 mistake.
    has_mistakes: Mapped[Optional[bool]] = mapped_column(Boolean, nullable=True)
    # Word timings for the player (app/alignment.py): off | pending |
    # running | done | failed, and the JSON {"source", "words": [...]}.
    alignment_status: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    word_timings: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    aligned_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )


class AnnotationSet(Base):
    """One saved version of a recording's mistake marks. Every save is a new
    row (history is never overwritten); the latest reviewer/admin version is
    authoritative, else the latest reciter version."""

    __tablename__ = "annotation_sets"
    __table_args__ = (
        UniqueConstraint("recording_id", "version", name="uq_annotation_version"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    recording_id: Mapped[int] = mapped_column(ForeignKey("recordings.id"), index=True)
    version: Mapped[int] = mapped_column(Integer)
    author_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    # reciter | reviewer | admin
    author_role: Mapped[str] = mapped_column(String(16))
    mistake_count: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = mapped_column(DateTime, index=True)


class AnnotationMistake(Base):
    __tablename__ = "annotation_mistakes"

    id: Mapped[int] = mapped_column(primary_key=True)
    set_id: Mapped[int] = mapped_column(ForeignKey("annotation_sets.id"), index=True)
    # Word index in the verse text split on spaces. For an insertion it is
    # the slot *before* that word (== word count: after the last word).
    word_index: Mapped[int] = mapped_column(Integer)
    # substitution | deletion | insertion | haraka | repetition | tajweed
    type: Mapped[str] = mapped_column(String(16))
    # tajweed only: madd | ghunna | idgham | ikhfa | qalqala | other
    subtype: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    start_ms: Mapped[int] = mapped_column(Integer)
    end_ms: Mapped[int] = mapped_column(Integer)
    # substitution only: what the reciter actually said (user's own text).
    said: Mapped[Optional[str]] = mapped_column(String(200), nullable=True)
    note: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    # Reviewer verdict on a reciter mark: confirmed | changed | not_mistake |
    # added (new from the reviewer). Null in reciter versions.
    review: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    # reciter | reviewer | admin — who first marked it.
    marked_by: Mapped[str] = mapped_column(String(16), default="reciter")


class PlatformSetting(Base):
    """Small admin-editable key/value settings."""

    __tablename__ = "platform_settings"

    key: Mapped[str] = mapped_column(String(64), primary_key=True)
    value: Mapped[str] = mapped_column(String(255))


class RecordingVote(Base):
    __tablename__ = "recording_votes"
    __table_args__ = (
        UniqueConstraint("recording_id", "user_id", name="uq_vote_once"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    recording_id: Mapped[int] = mapped_column(
        ForeignKey("recordings.id"), index=True
    )
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    # accept | reject
    verdict: Mapped[str] = mapped_column(String(8))
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )


class ClipReport(Base):
    __tablename__ = "clip_reports"

    id: Mapped[int] = mapped_column(primary_key=True)
    recording_id: Mapped[int] = mapped_column(
        ForeignKey("recordings.id"), index=True
    )
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    reason: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )


class ContactMessage(Base):
    __tablename__ = "contact_messages"

    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(120))
    email: Mapped[str] = mapped_column(String(255))
    subject: Mapped[Optional[str]] = mapped_column(String(200), nullable=True)
    message: Mapped[str] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )
    # Added by migrate_request_columns (nullable; old rows stay unread).
    read_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    replied_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)


class NotifySignup(Base):
    """An address that asked to hear when Tibyan launches (altibyan.app)."""

    __tablename__ = "notify_signups"

    id: Mapped[int] = mapped_column(primary_key=True)
    email: Mapped[str] = mapped_column(String(255), unique=True, index=True)
    lang: Mapped[str] = mapped_column(String(8), default="ar")
    wants_beta: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )
    # Beta testers an admin added to Google Play / TestFlight (nullable,
    # added by migrate_request_columns).
    play_added_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    testflight_added_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    # From the /beta form: comma list of ios / android / mac, and when it was
    # (last) asked for. Nullable, added by migrate_request_columns.
    beta_platforms: Mapped[Optional[str]] = mapped_column(String(32), nullable=True)
    beta_requested_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)

    @property
    def platforms(self) -> list[str]:
        return [p for p in (self.beta_platforms or "").split(",") if p]


class DeletionRequest(Base):
    """A request (from /voice) to delete recordings or a whole account."""

    __tablename__ = "deletion_requests"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[Optional[int]] = mapped_column(
        ForeignKey("users.id"), index=True, nullable=True
    )
    email: Mapped[str] = mapped_column(String(255))
    # recordings | account
    scope: Mapped[str] = mapped_column(String(16), default="account")
    details: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    # open | done | declined
    status: Mapped[str] = mapped_column(String(16), default="open", index=True)
    handled_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    handled_by: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )


class Notification(Base):
    """In-app notification; the text is rendered from `kind` + `data` in
    the reader's language, so one row serves Arabic and English."""

    __tablename__ = "notifications"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    kind: Mapped[str] = mapped_column(String(40))
    data: Mapped[Optional[str]] = mapped_column(Text, nullable=True)  # JSON
    url: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    read_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )


class PushSubscription(Base):
    """A browser's Web Push subscription for one user."""

    __tablename__ = "push_subscriptions"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    # sha256(endpoint): unique without a long-text index (MariaDB limits).
    endpoint_hash: Mapped[str] = mapped_column(String(64), unique=True, index=True)
    endpoint: Mapped[str] = mapped_column(Text)
    p256dh: Mapped[str] = mapped_column(String(255))
    auth: Mapped[str] = mapped_column(String(64))
    lang: Mapped[str] = mapped_column(String(8), default="ar")
    user_agent: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    failures: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )
    last_success_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)


class EvalSet(Base):
    """A frozen, held-out evaluation set. Its recordings never train."""

    __tablename__ = "eval_sets"

    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(64))
    created_by: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )


class EvalSetItem(Base):
    __tablename__ = "eval_set_items"
    __table_args__ = (
        UniqueConstraint("eval_set_id", "recording_id", name="uq_eval_item"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    eval_set_id: Mapped[int] = mapped_column(ForeignKey("eval_sets.id"), index=True)
    # No FK: an owner may delete the recording; the item then drops out.
    recording_id: Mapped[int] = mapped_column(Integer, index=True)


class TrainingJob(Base):
    """One fine-tune run on the Mac runner (see app/training.py)."""

    __tablename__ = "training_jobs"

    id: Mapped[int] = mapped_column(primary_key=True)
    status: Mapped[str] = mapped_column(String(16), default="queued", index=True)
    # nvidia-base | job:<id>
    base_model: Mapped[str] = mapped_column(String(64), default="nvidia-base")
    params: Mapped[str] = mapped_column(Text)  # JSON hyperparameters
    # JSON {"train": [recording ids]} frozen at creation.
    dataset: Mapped[str] = mapped_column(Text)
    eval_set_id: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    train_count: Mapped[int] = mapped_column(Integer, default=0)
    train_ms: Mapped[int] = mapped_column(Integer, default=0)
    note: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    created_by: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )

    runner: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    claimed_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    heartbeat_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    finished_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    progress: Mapped[float] = mapped_column(default=0.0)
    stage: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    error: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    # Model version the runner compared against (manifest version at claim).
    compared_version: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    metrics: Mapped[Optional[str]] = mapped_column(Text, nullable=True)  # JSON
    files: Mapped[Optional[str]] = mapped_column(Text, nullable=True)  # JSON

    decided_by: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    decided_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    published_version: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    previous_version: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)


class TrainingJobLog(Base):
    __tablename__ = "training_job_logs"

    id: Mapped[int] = mapped_column(primary_key=True)
    job_id: Mapped[int] = mapped_column(ForeignKey("training_jobs.id"), index=True)
    line: Mapped[str] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.current_timestamp()
    )


class AppReport(Base):
    """A bug report / problem / suggestion sent from the mobile app."""

    __tablename__ = "app_reports"

    id: Mapped[int] = mapped_column(primary_key=True)
    # bug | problem | suggestion | other
    type: Mapped[str] = mapped_column(String(16))
    description: Mapped[str] = mapped_column(Text)
    phone: Mapped[Optional[str]] = mapped_column(String(32), nullable=True)
    email: Mapped[Optional[str]] = mapped_column(String(254), nullable=True)
    app_version: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    platform: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    os_version: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    client_id: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    # SHA-256 of the client IP (with the secret key): rate limiting only.
    ip_hash: Mapped[str] = mapped_column(String(64), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, index=True)
    handled_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)


class GroupKhatma(Base):
    """«الختمة الجماعية»: shared by link, no accounts. Holds only what the
    feature needs; secrets are stored as SHA-256 hashes. Deleted 30 days
    after completion or 180 days after the last activity (group_khatma.py)."""

    __tablename__ = "group_khatmas"

    # secrets.token_urlsafe(16): 128 random bits, URL-safe, 22 chars.
    id: Mapped[str] = mapped_column(String(32), primary_key=True)
    title: Mapped[Optional[str]] = mapped_column(String(80), nullable=True)
    organizer: Mapped[Optional[str]] = mapped_column(String(40), nullable=True)
    # juz (30 parts) | hizb (60 parts)
    unit: Mapped[str] = mapped_column(String(8))
    parts: Mapped[int] = mapped_column(Integer)
    target_date: Mapped[Optional[date]] = mapped_column(Date, nullable=True)
    organizer_hash: Mapped[str] = mapped_column(String(64))
    created_at: Mapped[datetime] = mapped_column(DateTime)
    last_activity_at: Mapped[datetime] = mapped_column(DateTime, index=True)
    completed_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime, nullable=True, index=True
    )


class GroupKhatmaPart(Base):
    __tablename__ = "group_khatma_parts"
    __table_args__ = (UniqueConstraint("khatma_id", "number"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    khatma_id: Mapped[str] = mapped_column(
        ForeignKey("group_khatmas.id", ondelete="CASCADE"), index=True
    )
    number: Mapped[int] = mapped_column(Integer)
    # open | taken | done
    state: Mapped[str] = mapped_column(String(8), default="open")
    name: Mapped[Optional[str]] = mapped_column(String(40), nullable=True)
    secret_hash: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    claimed_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    done_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)


class DailyDownload(Base):
    """Hits on /download/<platform>, one row per platform per UTC day."""

    __tablename__ = "daily_downloads"
    __table_args__ = (UniqueConstraint("day", "platform"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    day: Mapped[date] = mapped_column(Date, index=True)
    platform: Mapped[str] = mapped_column(String(32))
    count: Mapped[int] = mapped_column(Integer, default=0)


class DailyPageView(Base):
    """Public page views, one row per path per UTC day. No cookies, no IPs."""

    __tablename__ = "daily_page_views"
    __table_args__ = (UniqueConstraint("day", "path"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    day: Mapped[date] = mapped_column(Date, index=True)
    path: Mapped[str] = mapped_column(String(191))
    count: Mapped[int] = mapped_column(Integer, default=0)


class DailyVisitor(Base):
    """One row per unique visitor per day: SHA-256 of (daily salt + IP +
    user agent). The salt is deleted once its day ends, so a hash can't be
    linked back to an IP or across days."""

    __tablename__ = "daily_visitors"
    __table_args__ = (UniqueConstraint("day", "visitor_hash"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    day: Mapped[date] = mapped_column(Date, index=True)
    visitor_hash: Mapped[str] = mapped_column(String(64))


class VisitSalt(Base):
    """Today's random salt, shared by all workers; older rows are deleted."""

    __tablename__ = "visit_salts"

    day: Mapped[date] = mapped_column(Date, primary_key=True)
    salt: Mapped[str] = mapped_column(String(64))


class CreditSource(Base):
    """One source credit served to the app by /api/credits (the
    assets/config/credits.json schema). The global file version lives in
    platform_settings["credits_version"] and goes up on every save."""

    __tablename__ = "credit_sources"

    id: Mapped[int] = mapped_column(primary_key=True)
    key: Mapped[str] = mapped_column(String(64), unique=True, index=True)
    ar_title: Mapped[str] = mapped_column(Text)
    ar_publisher: Mapped[str] = mapped_column(Text)
    ar_license: Mapped[str] = mapped_column(Text)
    ar_credit: Mapped[str] = mapped_column(Text)
    en_title: Mapped[str] = mapped_column(Text)
    en_publisher: Mapped[str] = mapped_column(Text)
    en_license: Mapped[str] = mapped_column(Text)
    en_credit: Mapped[str] = mapped_column(Text)
    url: Mapped[Optional[str]] = mapped_column(String(512), nullable=True)
    edition_version: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    # A generated file name under <media_dir>/credits/logos, never the upload's.
    logo: Mapped[Optional[str]] = mapped_column(String(128), nullable=True)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.now(), onupdate=func.now()
    )
