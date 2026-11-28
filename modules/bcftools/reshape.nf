process RESHAPE {
    tag "${params.species}:${tool}:${params.version}:${id}"

    label 'simple'
    label 'bcftools'

    publishDir("${params.output_dir}/annotations/${tool}", mode: 'copy')

    input:
    tuple val(assembly), val(tool), val(version), val(id),
          path(file), path(index),
          val(nvariants)

    output:
    tuple val(assembly), val(tool), val(version), val(id),
          path("${assembly}.${tool}.${version}.${id}.annotated.vcf.gz"),
          path("${assembly}.${tool}.${version}.${id}.annotated.vcf.gz.tbi"),
          env(nvariants)

    script:
    """
    #!/bin/bash
    set -euo pipefail

    # 1. Convert unique variant sites only (avoids redundant FASTA checks) and stream as uncompressed BCF (-Ou)
    bcftools convert \
        --tsv2vcf <(zcat ${file} | grep -v '^#' | cut -f 1-5 | uniq) \
        -c CHROM,POS,ID,REF,ALT \
        -f ${params.fasta} \
        --threads ${task.cpus} \
        -Ou | \
    # 2. Annotate with full multi-row TSV and write .tbi index on the fly
    bcftools annotate \
        -a ${file} \
        -c CHROM,POS,ID,REF,ALT,${tool} \
        -h <(zcat ${file} | grep '^##INFO=' | head -n 1) \
        --merge-logic ${tool}:unique \
        --threads ${task.cpus} \
        -Oz -o ${assembly}.${tool}.${version}.${id}.annotated.vcf.gz
    tabix -f ${assembly}.${tool}.${version}.${id}.annotated.vcf.gz
    nvariants=\$(bcftools index -n ${assembly}.${tool}.${version}.${id}.annotated.vcf.gz)
    """
}
