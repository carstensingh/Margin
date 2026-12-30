# Fixture PDF sources

Test PDFs for milestone 1, stored in `Fixtures/PDFs/` (git-ignored). Collected on 2026-12-29. All five are open access under CC BY 4.0.

| File | Title | Authors | Year | DOI | Source URL | License | Features |
|---|---|---|---|---|---|---|---|
| `01-two-column-ecology.pdf` | Seed dispersal by carnivores in temperate and tropical dry forests | F. A. Rubalcava-Castillo, J. Sosa-Ramírez, J. de J. Luna-Ruíz, A. G. Valdivia-Flores, L. I. Íñiguez-Dávalos | 2021 | 10.1002/ece3.7201 | https://pmc.ncbi.nlm.nih.gov/articles/PMC8093685/ | CC BY 4.0 | two-column, tables, figures |
| `02-two-column-physics.pdf` | Quantum arbitrary waveform generator | K. Takase, A. Kawasaki, B. K. Jeong, T. Kashiwazaki, T. Kazama, K. Enbutsu, K. Watanabe, T. Umeki, S. Miki, H. Terai, M. Yabuno, F. China, W. Asavanant, M. Endo, J. Yoshikawa, A. Furusawa | 2022 | 10.1126/sciadv.add4019 | https://pmc.ncbi.nlm.nih.gov/articles/PMC9616494/ | CC BY 4.0 | two-column, figures, equations |
| `03-two-column-social-science.pdf` | Heterogeneities in the latent functions of employment: New findings from a large-scale German survey | S. Bähr, B. Batinic, M. Collischon | 2022 | 10.3389/fpsyg.2022.909558 | https://pmc.ncbi.nlm.nih.gov/articles/PMC9428713/ | CC BY 4.0 | two-column, tables, figures, equations, footnotes |
| `04-single-column-math.pdf` | Lee–Yang Circle Theorem for the O(D) Model | D.-Z. Liu | 2026 | 10.48550/arXiv.2612.44175 | https://arxiv.org/abs/2612.44175v1 | CC BY 4.0 | equations |
| `05-scanned-medicine.pdf` | Experiences in the Control of Long Term Anticoagulent Treatment | A. B. Raper | 1966 | none | https://pmc.ncbi.nlm.nih.gov/articles/PMC5068013/ | CC BY 4.0 | scanned, tables, figures |

## File details

Page counts and text were checked with PDFKit. "Characters" is the count of non-whitespace characters in the text layer. Mention counts come from the PMC XML record for 01 to 03 and from the PDF text for 04.

| File | Pages | Characters | "Figure N" or "Fig. N" mentions | "Table N" mentions | Display equations | SHA-256 |
|---|---|---|---|---|---|---|
| `01-two-column-ecology.pdf` | 14 | 58,962 | 17 | 8 | 0 | `ae0bf9485f2d298ef05a314350280117a01adeddb765f8a7592a0ae41816d068` |
| `02-two-column-physics.pdf` | 9 | 44,758 | 22 | 0 | 36 | `3722f794f4188d3ff7f4e740522412a46bdcb223f58427ff6fd1c09e99e97d13` |
| `03-two-column-social-science.pdf` | 17 | 68,822 | 9 | 3 | 3 | `9eae41a8143396fb55b797753495f696c45eefa359223f8a226cd68de73283bd` |
| `04-single-column-math.pdf` | 19 | 35,475 | 0 | 0 | about 41 numbered | `2db77806d0c810994a558a3a5c6f9746f538cff2d63deaeb3b6da7c79a380c68` |
| `05-scanned-medicine.pdf` | 5 | 0 | no text layer | no text layer | 0 | `30f0d84b88e59060e6554748604b4d4a62a5804f690e9952578e7c7d10ea0798` |

Notes per file:

- 01: three tables and six figures. Journal: Ecology and Evolution 11(9):3794–3807.
- 02: five figures and 36 display equations, no tables. Journal: Science Advances 8(43):eadd4019. The PDF's title attribute is "Science Journals — AAAS", not the paper title.
- 03: two tables, five figures, three display equations and 13 footnotes. Journal: Frontiers in Psychology 13:909558.
- 04: arXiv preprint, version 1, listed under math.PR. Single column, no figures or tables.
- 05: single column, book scan. The page images contain "TABLE I" (Roman numeral), "Fig. 1" and "Fig. 2". Journal: Bristol Medico-Chirurgical Journal 81(4):69–73. The article has no DOI.

## How the files were obtained

- 01, 02, 03 and the original of 05 were downloaded with curl from the PMC Open Access cloud bucket, `https://pmc-oa-opendata.s3.amazonaws.com/PMC<id>.1/PMC<id>.1.pdf`. The PMC article pages answer curl with a reCAPTCHA check, so the PDFs and the license records came from the bucket.
- 04 was downloaded with curl from `https://arxiv.org/pdf/2612.44175`.

## How the licenses were checked

- 01, 02, 03, 05: the `<license>` element of each article's PMC XML record and the `license_code` field of its PMC metadata JSON, both in the same bucket. All four give `https://creativecommons.org/licenses/by/4.0/`.
- 01 and 03: Crossref also lists CC BY 4.0 for the DOI.
- 02: Crossref lists no license. The first page of the PDF states "License 4.0 (CC BY)".
- 04: the arXiv abstract page links to `http://creativecommons.org/licenses/by/4.0/`.
- The PMC HTML landing pages were not read, because of the reCAPTCHA check.

## Change made to file 05

File 05 is a modified copy. The PDF that PMC serves for PMC5068013 is a page scan with a hidden OCR text layer (13,901 characters). To get image-only pages, each page was rendered at 250 dpi and saved as a JPEG image in a new PDF, which removes the text layer and the document attributes. The result has no fonts and no text on any page. CC BY 4.0 permits this change, and this section is the required statement of it.

Every digitized PMC article sampled under CC BY or CC0 had a hidden OCR text layer: about 80 articles from 1853 to 2009, including Bristol Medico-Chirurgical Journal, Medical Journal of the South-West, The Hospital, British Journal of Cancer and Journal of Research of the National Bureau of Standards. No unmodified image-only scan was found.

## Attribution

Each paper is credited to the authors and journal listed in the first table and is used under CC BY 4.0. File 05 is a digitized copy from PubMed Central, modified as described above.
