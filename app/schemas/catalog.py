"""Pydantic DTOs for the read-only catalog endpoints
(IMPLEMENTATION_PLAN.md Section 10): the reference data a client needs
to turn the ids used by `/appointments` and `/availability` into names.
"""
from __future__ import annotations

import uuid

from pydantic import BaseModel, ConfigDict


class DealerResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str


class ServiceTypeResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    duration_minutes: int


class VehicleResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    dealer_id: uuid.UUID
    vin: str
    owner_name: str


class TechnicianResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    dealer_id: uuid.UUID
    name: str


class ServiceBayResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    dealer_id: uuid.UUID
    name: str
