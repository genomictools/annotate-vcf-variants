process FORMAT_VCF {
    tag "${assembly}:${tool}:${version}:${id}"

    label 'simple'
    label 'bcftools'


    input:
    tuple val(assembly), val(tool), val(version), val(id),
          path(file), path(index), val(nvariants_in)

    output:
    tuple val(assembly), val(tool), val(version), val(id),
          path("${assembly}.${tool}.${version}.${id}.annotations.tsv.gz"),
          path("${assembly}.${tool}.${version}.${id}.annotations.tsv.gz.tbi"),
          env(nvariants)

    script:
    // INFO ID written by the tool inside its VCF output
    def src = tool == 'vep' ? 'vep' : tool == 'spliceai' ? 'SpliceAI' : tool
    def out = "${assembly}.${tool}.${version}.${id}.annotations.tsv.gz"
    """
    #!/bin/bash
    set -euo pipefail

    # Header line: same INFO definition, renamed to the tool and declared per ALT allele
    bcftools view -h ${file} | \
        awk '\$0 ~ /^##INFO=<ID=${src},/ && !done { print; done = 1 }' | \
        sed 's/ID=[^,]*/ID=${tool}/; s/Number=[^,]*/Number=A/' | \
        bgzip -c > ${out}

    # One row per allele: CHROM POS REF ALT VALUE ("," inside a value becomes "~")
    bcftools query -f '%CHROM\\t%POS\\t%REF\\t%ALT\\t%INFO/${src}\\n' ${file} | \
        awk 'BEGIN { FS = OFS = "\\t" } \$5 != "." && \$5 != "" { gsub(/,/, "~", \$5); print }' | \
        LC_ALL=C sort -k1,1 -k2,2n -k3,3 -k4,4 | \
        awk 'BEGIN { FS = OFS = "\\t" }
             { k = \$1 FS \$2 FS \$3 FS \$4
               if (k == pk) { printf "~%s", \$5 }
               else { if (NR > 1) printf "\\n"; printf "%s\\t%s", k, \$5; pk = k } }
             END { if (NR > 0) printf "\\n" }' | \
        bgzip -c >> ${out}

    tabix -s1 -b2 -e2 ${out}

    nvariants=\$(zcat ${out} | grep -vc '^#' || true)
    [ "\$nvariants" -gt 0 ] || echo "WARNING: no annotations for ${tool} ${id}" >&2
    """
}

process FORMAT_TSV {
    tag "${assembly}:${tool}:${version}:${id}"

    label 'simple'
    label 'bcftools'


    input:
    tuple val(assembly), val(tool), val(version), val(id),
          path(file), val(nvariants_in)

    output:
    tuple val(assembly), val(tool), val(version), val(id),
          path("${assembly}.${tool}.${version}.${id}.annotations.tsv.gz"),
          path("${assembly}.${tool}.${version}.${id}.annotations.tsv.gz.tbi"),
          env(nvariants)

    script:
    def out = "${assembly}.${tool}.${version}.${id}.annotations.tsv.gz"
    """
    #!/bin/bash
    set -euo pipefail

    # Two layouts: "CHROM POS ID REF ALT <values>" (atSNP) or "<chrom:pos:ref>alt> <values>" (AlphaGenome, DeepMVP)
    if [ "\$(head -1 ${file} | cut -f1)" = "CHROM" ]; then START=6; else START=1; fi

    # Header line: INFO definition built from the tool's value columns, declared per ALT allele
    HEADER_DESC=\$(head -1 ${file} | cut -f\${START}- | tr '\\t' '|' | tr -s ' ' '_')
    echo "##INFO=<ID=${tool},Number=A,Type=String,Description=\\"Format: \${HEADER_DESC}\\">" | bgzip -c > ${out}

    # Column used to rank rows within an allele (largest absolute value first); none for other tools
    SCORE_NAME=${tool == 'atsnp' ? 'log_lik_ratio' : tool == 'alphagenome' ? 'quantile_score' : ''}
    SCORE_IDX=0
    if [ -n "\$SCORE_NAME" ]; then
        SCORE_IDX=\$(head -1 ${file} | tr '\\t' '\\n' | grep -nx "\$SCORE_NAME" | cut -d: -f1 || true)
        SCORE_IDX=\${SCORE_IDX:-0}
    fi

    # One row per allele and value: CHROM POS REF ALT VALUE SCORE
    tail -n +2 ${file} | \
        awk -v start=\$START -v sc=\$SCORE_IDX 'BEGIN { FS = OFS = "\\t" }
             { if (start == 6) { chrom = \$1; pos = \$2; ref = \$4; alt = \$5 }
               else { split(\$1, a, ":|>"); chrom = a[1]; pos = a[2]; ref = a[3]; alt = a[4] }
               merged = \$start
               for (i = start + 1; i <= NF; i++) merged = merged "|" \$i
               gsub(/[[:space:]]+/, "_", merged)
               gsub(/,/, "~", merged)
               s = (sc > 0) ? \$sc + 0 : 0
               if (s < 0) s = -s
               print chrom, pos, ref, alt, merged, s }' | \
        LC_ALL=C sort -k1,1 -k2,2n -k3,3 -k4,4 -k6,6gr | \
        awk -v top=${params.top_n} 'BEGIN { FS = OFS = "\\t" }
             { k = \$1 FS \$2 FS \$3 FS \$4
               if (k != pk) { if (NR > 1) printf "\\n"; pk = k; n = 0 }
               n++
               if (top == 0 || n <= top) {
                   if (n == 1) printf "%s\\t%s", k, \$5; else printf "~%s", \$5
               } }
             END { if (NR > 0) printf "\\n" }' | \
        bgzip -c >> ${out}

    tabix -s1 -b2 -e2 ${out}

    nvariants=\$(zcat ${out} | grep -vc '^#' || true)
    [ "\$nvariants" -gt 0 ] || echo "WARNING: no annotations for ${tool} ${id}" >&2
    """
}
