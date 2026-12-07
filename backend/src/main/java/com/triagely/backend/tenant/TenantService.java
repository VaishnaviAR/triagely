package com.triagely.backend.tenant;

import com.triagely.backend.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
@RequiredArgsConstructor
public class TenantService {

    private final TenantRepository tenantRepository;

    @Transactional(readOnly = true)
    public PublicTenantResponse getPublicInfo(String slug) {
        Tenant tenant = tenantRepository.findBySlug(slug)
                .filter(t -> t.getStatus() == TenantStatus.ACTIVE)
                .orElseThrow(() -> new NotFoundException("Tenant not found"));

        return new PublicTenantResponse(tenant.getSlug(), tenant.getName());
    }
}