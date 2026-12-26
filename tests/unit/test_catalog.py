"""Unit tests for `CatalogService` and its endpoints, using the
in-memory fakes from `tests/unit/conftest.py` (no DB)."""
from __future__ import annotations

import uuid
from unittest.mock import MagicMock

import pytest
from fastapi.testclient import TestClient

from app.api.deps import get_catalog_service
from app.core.exceptions import NotFoundError
from app.main import create_app
from app.services.catalog import CatalogService
from tests.unit.conftest import (
    FakeSimpleRepo,
    make_bay,
    make_dealer,
    make_service_type,
    make_technician,
    make_vehicle,
)


@pytest.fixture
def catalog_service(dealer, other_dealer) -> CatalogService:
    service = CatalogService(db=MagicMock())
    service.dealers = FakeSimpleRepo([dealer, other_dealer])
    service.service_types = FakeSimpleRepo(
        [make_service_type(name="Tire Rotation"), make_service_type(name="Oil Change")]
    )
    service.vehicles = FakeSimpleRepo(
        [
            make_vehicle(dealer, owner_name="Zoe"),
            make_vehicle(dealer, owner_name="Adam"),
            make_vehicle(other_dealer, owner_name="Elsewhere"),
        ]
    )
    service.technicians = FakeSimpleRepo(
        [
            make_technician(dealer, name="Bob"),
            make_technician(dealer, name="Alice"),
            make_technician(other_dealer, name="Elsewhere"),
        ]
    )
    service.bays = FakeSimpleRepo(
        [
            make_bay(dealer, name="Bay B"),
            make_bay(dealer, name="Bay A"),
            make_bay(other_dealer, name="Elsewhere"),
        ]
    )
    return service


@pytest.fixture
def client(catalog_service):
    app = create_app()
    app.dependency_overrides[get_catalog_service] = lambda: catalog_service
    return TestClient(app)


class TestCatalogService:
    def test_global_lists_are_sorted_by_name(self, catalog_service):
        assert [d.name for d in catalog_service.list_dealers()] == ["Other Dealer", "Test Dealer"]
        assert [s.name for s in catalog_service.list_service_types()] == [
            "Oil Change",
            "Tire Rotation",
        ]

    def test_dealer_lists_are_scoped_and_sorted(self, catalog_service, dealer):
        assert [v.owner_name for v in catalog_service.list_vehicles(dealer.id)] == ["Adam", "Zoe"]
        assert [t.name for t in catalog_service.list_technicians(dealer.id)] == ["Alice", "Bob"]
        assert [b.name for b in catalog_service.list_bays(dealer.id)] == ["Bay A", "Bay B"]

    @pytest.mark.parametrize("method", ["list_vehicles", "list_technicians", "list_bays"])
    def test_unknown_dealer_raises_not_found(self, catalog_service, method):
        with pytest.raises(NotFoundError):
            getattr(catalog_service, method)(uuid.uuid4())

    def test_dealer_without_resources_returns_empty_list(self, catalog_service):
        empty = make_dealer(name="Empty")
        catalog_service.dealers.add_item(empty)
        assert catalog_service.list_vehicles(empty.id) == []


class TestCatalogEndpoints:
    def test_global_endpoints(self, client):
        dealers = client.get("/api/v1/dealers")
        assert dealers.status_code == 200
        assert set(dealers.json()[0]) == {"id", "name"}

        service_types = client.get("/api/v1/service-types")
        assert service_types.status_code == 200
        assert service_types.json()[0]["name"] == "Oil Change"
        assert service_types.json()[0]["duration_minutes"] == 30

    @pytest.mark.parametrize("resource", ["vehicles", "technicians", "bays"])
    def test_dealer_scoped_endpoints(self, client, dealer, resource):
        response = client.get(f"/api/v1/dealers/{dealer.id}/{resource}")
        assert response.status_code == 200
        assert len(response.json()) == 2
        assert {item["dealer_id"] for item in response.json()} == {str(dealer.id)}

    @pytest.mark.parametrize("resource", ["vehicles", "technicians", "bays"])
    def test_unknown_dealer_returns_404_envelope(self, client, resource):
        response = client.get(f"/api/v1/dealers/{uuid.uuid4()}/{resource}")
        assert response.status_code == 404
        assert response.json()["code"] == "not_found"
