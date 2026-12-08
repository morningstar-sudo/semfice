"""MVP matrix, stage 4, spreadsheet (see docs/MVP_TESTS.md).

The spreadsheet does not exist yet.
"""
import pytest


@pytest.mark.skip(reason="T4.1 not implemented: no cell storage")
def test_t4_1_chunk_storage_and_upgrade():
    pass


@pytest.mark.skip(reason="T4.2 not implemented: no formula parser (note: column 50000 is BUYB, not BWRP)")
def test_t4_2_columns_beyond_xfd():
    pass


@pytest.mark.skip(reason="T4.3 not implemented: no formula engine")
def test_t4_3_avx2_sum_and_average():
    pass


@pytest.mark.skip(reason="T4.4 not implemented: no formula engine")
def test_t4_4_dependency_graph_and_cycles():
    pass


@pytest.mark.skip(reason="T4.5 not implemented: no formula engine")
def test_t4_5_relative_reference_paste():
    pass


@pytest.mark.skip(reason="T4.6 not implemented: no excel application")
def test_t4_6_headless_eval_and_csv():
    pass
