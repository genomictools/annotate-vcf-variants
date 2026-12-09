process ANNOTATE {
    tag "${cohort}:${assembly}:${version}"

    label 'simple'
    label 'bcftools'

    publishDir("${params.output_dir}/annotated/", mode: 'copy')

    input:
    tuple val(cohort), path(vcf), path(vcf_index),
          val(assembly), val(tool), val(version),
          path(anno_tsv), path(anno_index),
          val(nvariants)

    output:
    tuple val(cohort), val(assembly), val(version),
          path("${cohort}.${assembly}.${version}.vcf.gz"),
          path("${cohort}.${assembly}.${version}.log")

    script:
    def tools = tool instanceof List ? tool : [tool]
    def files = anno_tsv instanceof List ? anno_tsv : [anno_tsv]
    def out   = "${cohort}.${assembly}.${version}.vcf.gz"
    def sep   = ' | \\\n        '

    // Per-tool INFO header line, stored as the first line of each annotation file
    def headers = []
    tools.eachWithIndex { t, i -> headers << "gzip -dc ${files[i]} | sed -n 1p > ${t}.hdr" }

    // 1. One row per site (ALT list as in the original VCF) and tool, with the per-allele values in ALT
    //    order ("." for alleles without a value). bcftools norm -m+any is avoided because it drops the
    //    values of sites that contain a "*" allele.
    def sites = []
    tools.eachWithIndex { t, i ->
        sites << "bcftools query -f '%CHROM\\t%POS\\t%REF\\t%ALT\\n' ${vcf} | sort -u | awk 'BEGIN { FS = OFS = \"\\t\" } NR == FNR { if (\$0 !~ /^#/) v[\$1 FS \$2 FS \$3 FS \$4] = \$5; next } { n = split(\$4, a, \",\"); out = \"\"; found = 0; for (j = 1; j <= n; j++) { x = v[\$1 FS \$2 FS \$3 FS a[j]]; if (x == \"\") x = \".\"; else found = 1; out = out (j > 1 ? \",\" : \"\") x } if (found) print \$1, \$2, \$3, \$4, out }' <(gzip -dc ${files[i]}) - | LC_ALL=C sort -k1,1 -k2,2n | bgzip -c > ${t}.sites.tsv.gz"
        sites << "tabix -s1 -b2 -e2 ${t}.sites.tsv.gz"
    }

    // 2. Copy the values onto the original records, leaving everything else untouched
    def copy = []
    tools.eachWithIndex { t, i ->
        def input  = i == 0 ? " ${vcf}" : ''
        def output = i == tools.size() - 1 ? "-Oz -o ${out}" : '-Ou'
        copy << "bcftools annotate -a ${t}.sites.tsv.gz -h ${t}.hdr -c CHROM,POS,REF,ALT,INFO/${t} ${output}${input}"
    }

    """
    #!/bin/bash
    set -euo pipefail

    ${headers.join('\n    ')}

    ${sites.join('\n    ')}

    ${copy.join(sep)}

    echo "annotated with: ${tools.join(',')}" > ${cohort}.${assembly}.${version}.log
    """
}
