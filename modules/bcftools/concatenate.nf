process CONCATENATE {
    tag "${assembly}:${tool}:${version}"

    label 'simple'
    label 'bcftools'

    publishDir("${params.output_dir}/annotations/${tool}", mode: 'copy')

    input:
    tuple val(assembly), val(tool), val(version), val(id),
          path(file), path(index),
          val(nvariants_in)

    output:
    tuple val(assembly), val(tool), val(version),
          path("${assembly}.${tool}.${version}.annotations.tsv.gz"),
          path("${assembly}.${tool}.${version}.annotations.tsv.gz.tbi"),
          env(nvariants)

    script:
    def files = file instanceof List ? file : [file]
    def out   = "${assembly}.${tool}.${version}.annotations.tsv.gz"
    """
    #!/bin/bash
    set -euo pipefail

    FILES=\$(echo "${files.join('\n')}" | sort -V)

    # Header line (identical in every chunk), then merge the chunks, which are already sorted
    zcat \$(echo \$FILES | cut -d' ' -f1) | sed -n 1p | bgzip -c > ${out}
    i=0
    for f in \$FILES; do zcat \$f | { grep -v '^#' || true; } > rows.\$i.tsv; i=\$((i + 1)); done
    LC_ALL=C sort -m -k1,1 -k2,2n -k3,3 -k4,4 rows.*.tsv | bgzip -c >> ${out}
    rm -f rows.*.tsv

    tabix -s1 -b2 -e2 ${out}

    nvariants=\$(zcat ${out} | grep -vc '^#' || true)
    """
}
