"""
Sign in with Google: POST /v1/auth/google {idToken} -> the same tokens as a login.

Concept: the app asks Google (on the phone) who the player is. Google answers
with an ID TOKEN: a JWT, signed by Google, that says "this is kofi@gmail.com,
and the email is verified". The API never sees a Google password. It checks
three things before trusting the token (see docs/handbook/06-security.md):

  1. the SIGNATURE, with Google's public keys (published at a fixed address,
     cached by PyJWKClient, rotated by Google now and then);
  2. the AUDIENCE ("aud"): the token was made for OUR app, not someone else's
     (settings.google_client_ids, the "Web client" id from Firebase);
  3. the ISSUER and expiry: it came from accounts.google.com and is fresh.

Then: an account with that email logs in; no account means a new one. A
Google-only account gets a random password nobody knows, so the email and
password login simply never matches it.
"""

from __future__ import annotations

import secrets
from functools import cache

import jwt
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, ConfigDict, Field
from pydantic.alias_generators import to_camel

from ..config import settings
from ..log import get_logger
from . import auth, store

router = APIRouter()
log = get_logger(__name__)
GOOGLE_KEYS = "https://www.googleapis.com/oauth2/v3/certs"
ISSUERS = ("accounts.google.com", "https://accounts.google.com")


class GoogleIn(BaseModel):
    model_config = ConfigDict(alias_generator=to_camel, populate_by_name=True)
    id_token: str = Field(min_length=20, max_length=4096)


@cache
def _keys() -> jwt.PyJWKClient:
    return jwt.PyJWKClient(GOOGLE_KEYS, cache_keys=True)


def verify(token: str) -> dict:
    """Checks Google's signature, our audience, the issuer and expiry. Returns the claims."""
    audiences = settings().google_client_ids
    if not audiences:
        raise HTTPException(503, "Google sign-in isn't set up yet.")
    try:
        key = _keys().get_signing_key_from_jwt(token).key
        claims = jwt.decode(token, key, algorithms=["RS256"], audience=audiences)
    except jwt.PyJWTError:
        raise HTTPException(401, "Google couldn't confirm it's you. Try again.") from None
    if claims.get("iss") not in ISSUERS:
        raise HTTPException(401, "Google couldn't confirm it's you. Try again.")
    return claims


@router.post("/auth/google")
def google(body: GoogleIn) -> dict:
    claims = verify(body.id_token)
    email = str(claims.get("email") or "").strip().lower()
    if not email or not claims.get("email_verified"):
        raise HTTPException(401, "Your Google account needs a confirmed email.")
    user = store.user_by_email(email)
    new = user is None
    if user is None:
        user = store.create_user(email, auth.hash_password(secrets.token_urlsafe(32)))
    log.info("player.google", user_id=user["id"], new=new)
    return auth.issue_tokens(user)
