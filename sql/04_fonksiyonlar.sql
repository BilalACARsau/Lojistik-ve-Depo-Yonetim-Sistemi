-- 04: Fonksiyonlar ve sakli yordamlar (tekrar calistirilabilir)

-- 1) Urun adi veya koduna gore arama (bos metin tum urunleri getirir)
CREATE OR REPLACE FUNCTION fn_urun_ara(p_kelime TEXT)
RETURNS TABLE (
    urun_id INT, urun_kodu VARCHAR, urun_adi VARCHAR, kategori_adi VARCHAR,
    depo_adi VARCHAR, raf_id INT, raf_kodu VARCHAR, miktar INT
) AS $$
    SELECT u.urun_id, u.urun_kodu, u.urun_adi, k.kategori_adi,
           d.depo_adi, r.raf_id, r.raf_kodu, s.miktar
    FROM urun u
    JOIN kategori k ON k.kategori_id = u.kategori_id
    LEFT JOIN stok s ON s.urun_id = u.urun_id
    LEFT JOIN raf r ON r.raf_id = s.raf_id
    LEFT JOIN depo_bolgesi b ON b.bolge_id = r.bolge_id
    LEFT JOIN depo d ON d.depo_id = b.depo_id
    WHERE u.urun_adi ILIKE '%' || p_kelime || '%'
       OR u.urun_kodu ILIKE '%' || p_kelime || '%'
    ORDER BY u.urun_kodu, r.raf_id;
$$ LANGUAGE sql STABLE;

-- 2) Raftaki stok miktarini gunceller (logu tetikleyici yazar)
CREATE OR REPLACE PROCEDURE sp_stok_guncelle(p_urun_id INT, p_raf_id INT, p_yeni_miktar INT)
LANGUAGE plpgsql AS $$
BEGIN
    IF p_yeni_miktar IS NULL OR p_yeni_miktar < 0 THEN
        RAISE EXCEPTION 'Miktar sifir veya pozitif olmali.';
    END IF;

    UPDATE stok SET miktar = p_yeni_miktar, son_guncelleme = CURRENT_TIMESTAMP
    WHERE urun_id = p_urun_id AND raf_id = p_raf_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Bu rafta bu urunun stok kaydi yok.';
    END IF;
END;
$$;

-- 3) Depo doluluk yuzdesi (hacme gore)
CREATE OR REPLACE FUNCTION fn_depo_doluluk_orani(p_depo_id INT)
RETURNS NUMERIC AS $$
    SELECT ROUND(COALESCE(SUM(s.miktar * u.birim_hacim_m3), 0) * 100 / d.kapasite_m3, 2)
    FROM depo d
    LEFT JOIN depo_bolgesi b ON b.depo_id = d.depo_id
    LEFT JOIN raf r ON r.bolge_id = b.bolge_id
    LEFT JOIN stok s ON s.raf_id = r.raf_id
    LEFT JOIN urun u ON u.urun_id = s.urun_id
    WHERE d.depo_id = p_depo_id
    GROUP BY d.depo_id, d.kapasite_m3;
$$ LANGUAGE sql STABLE;

-- 4) Sevkiyat ve detayini tek islemde olusturur
CREATE OR REPLACE PROCEDURE sp_sevkiyat_olustur(
    p_musteri_id INT, p_depo_id INT, p_arac_id INT,
    p_urun_id INT, p_raf_id INT, p_adet INT,
    INOUT p_sevkiyat_id INT DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE
    v_fiyat NUMERIC(10,2);
BEGIN
    SELECT birim_fiyat INTO v_fiyat FROM urun WHERE urun_id = p_urun_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Urun bulunamadi.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM stok
                   WHERE urun_id = p_urun_id AND raf_id = p_raf_id AND miktar >= p_adet) THEN
        RAISE EXCEPTION 'Secilen rafta yeterli stok yok.';
    END IF;

    -- Arac, raf ve stok islemleri tetikleyicilerle kontrol edilir
    INSERT INTO sevkiyat (musteri_id, cikis_depo_id, arac_id)
    VALUES (p_musteri_id, p_depo_id, p_arac_id)
    RETURNING sevkiyat_id INTO p_sevkiyat_id;

    INSERT INTO sevkiyat_detay (sevkiyat_id, urun_id, raf_id, adet, birim_fiyat)
    VALUES (p_sevkiyat_id, p_urun_id, p_raf_id, p_adet, v_fiyat);
END;
$$;