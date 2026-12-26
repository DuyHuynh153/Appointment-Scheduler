"""Read-only catalog endpoints (IMPLEMENTATION_PLAN.md Section 10).

HTTP concerns only; see `app/services/catalog.py`.
"""
from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends

from app.api.deps import get_catalog_service
from app.schemas.catalog import (
    DealerResponse,
    ServiceBayResponse,
    ServiceTypeResponse,
    TechnicianResponse,
    VehicleResponse,
)
from app.services.catalog import CatalogService

router = APIRouter(tags=["catalog"])


@router.get("/dealers", response_model=list[DealerResponse])
def list_dealers(
    service: CatalogService = Depends(get_catalog_service),
) -> list[DealerResponse]:
    return [DealerResponse.model_validate(d) for d in service.list_dealers()]


@router.get("/dealers/{dealer_id}/vehicles", response_model=list[VehicleResponse])
def list_vehicles(
    dealer_id: uuid.UUID,
    service: CatalogService = Depends(get_catalog_service),
) -> list[VehicleResponse]:
    return [VehicleResponse.model_validate(v) for v in service.list_vehicles(dealer_id)]


@router.get("/dealers/{dealer_id}/technicians", response_model=list[TechnicianResponse])
def list_technicians(
    dealer_id: uuid.UUID,
    service: CatalogService = Depends(get_catalog_service),
) -> list[TechnicianResponse]:
    return [TechnicianResponse.model_validate(t) for t in service.list_technicians(dealer_id)]


@router.get("/dealers/{dealer_id}/bays", response_model=list[ServiceBayResponse])
def list_bays(
    dealer_id: uuid.UUID,
    service: CatalogService = Depends(get_catalog_service),
) -> list[ServiceBayResponse]:
    return [ServiceBayResponse.model_validate(b) for b in service.list_bays(dealer_id)]


@router.get("/service-types", response_model=list[ServiceTypeResponse])
def list_service_types(
    service: CatalogService = Depends(get_catalog_service),
) -> list[ServiceTypeResponse]:
    return [ServiceTypeResponse.model_validate(s) for s in service.list_service_types()]
