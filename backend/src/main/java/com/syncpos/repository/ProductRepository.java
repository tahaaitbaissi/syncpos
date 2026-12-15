package com.syncpos.repository;

import com.syncpos.domain.entity.Product;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

/**
 * Product persistence, including the atomic stock update used by sync.
 */
public interface ProductRepository extends JpaRepository<Product, Long> {

    Optional<Product> findByBarcode(String barcode);

    Optional<Product> findByIdAndActiveTrue(Long id);

    List<Product> findAllByIdInAndActiveTrue(Collection<Long> ids);

    @EntityGraph(attributePaths = {"category"})
    @Query("select p from Product p order by p.name asc")
    List<Product> findAllWithCategoryOrderByName();

    boolean existsByBarcode(String barcode);

    boolean existsByBarcodeAndIdNot(String barcode, Long id);

    boolean existsByCategoryIdAndActiveTrue(Long categoryId);

    @Query("""
            select p from Product p
            where p.active = true
              and (lower(p.name) like lower(concat('%', :q, '%'))
                   or p.barcode like concat('%', :q, '%'))
              and (:categoryId is null or p.category.id = :categoryId)
              and p.updatedAt > :updatedSince
            """)
    Page<Product> searchActive(
            @Param("q") String q,
            @Param("categoryId") Long categoryId,
            @Param("updatedSince") Instant updatedSince,
            Pageable pageable);

    @Modifying(flushAutomatically = true)
    @Query("""
            update Product p
               set p.stockQuantity = p.stockQuantity + :delta,
                   p.updatedAt = :now
             where p.id = :id
               and p.stockQuantity + :delta >= 0
            """)
    int adjustStock(
            @Param("id") Long id,
            @Param("delta") int delta,
            @Param("now") Instant now);
}
