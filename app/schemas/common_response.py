"""Common response models shared by API endpoints."""

from pydantic import BaseModel


class PingResponse(BaseModel):
    status: bool
    msg: str
