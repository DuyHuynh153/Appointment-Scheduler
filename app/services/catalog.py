"""CatalogService - read-only listings of reference data (dealers,
service types, and a dealer's vehicles/technicians/bays).

Framework-agnostic like the other services. Never locks or writes.
Results are sorted by display name here rather than in the
repositories, because technician/bay repositories must keep returning
rows in primary key order for `BookingService` locking (ADR-005).
"""
from __future__ import annotations

import uuid

from sqlalchemy.orm import Session

from app.core.exceptions import NotFoundError
from app.models.dealer import Dealer
from app.models.service_bay import ServiceBay
from app.models.service_type import ServiceType
from app.models.technician import Technician
from app.models.vehicle import Vehicle
from app.repositories.dealer import DealerRepository
from app.repositories.service_bay import ServiceBayRepository
from app.repositories.service_type import ServiceTypeRepository
from app.repositories.technician import TechnicianRepository
from app.repositories.vehicle import VehicleRepository


class CatalogService:
    def __init__(self, db: Session) -> None:
        self.dealers = DealerRepository(db)
        self.vehicles = VehicleRepository(db)
        self.service_types = ServiceTypeRepository(db)
        self.technicians = TechnicianRepository(db)
        self.bays = ServiceBayRepository(db)

    def list_dealers(self) -> list[Dealer]:
        return sorted(self.dealers.list_all(), key=lambda d: (d.name, d.id))

    def list_service_types(self) -> list[ServiceType]:
        return sorted(self.service_types.list_all(), key=lambda s: (s.name, s.id))

    def list_vehicles(self, dealer_id: uuid.UUID) -> list[Vehicle]:
        self._require_dealer(dealer_id)
        return sorted(
            self.vehicles.list_by_dealer(dealer_id), key=lambda v: (v.owner_name, v.vin)
        )

    def list_technicians(self, dealer_id: uuid.UUID) -> list[Technician]:
        self._require_dealer(dealer_id)
        return sorted(self.technicians.list_by_dealer(dealer_id), key=lambda t: (t.name, t.id))

    def list_bays(self, dealer_id: uuid.UUID) -> list[ServiceBay]:
        self._require_dealer(dealer_id)
        return sorted(self.bays.list_by_dealer(dealer_id), key=lambda b: (b.name, b.id))

    def _require_dealer(self, dealer_id: uuid.UUID) -> None:
        if self.dealers.get_by_id(dealer_id) is None:
            raise NotFoundError(f"Dealer {dealer_id} not found.")
