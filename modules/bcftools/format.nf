process FORMAT {
    tag "${assembly}:${tool}:${version}:${id}"

    label 'simple'
    label 'bcftools'

    publishDir("${params.output_dir}/annotations/${tool}", mode: 'copy')

    input:
    tuple val(assembly), val(tool), val(version), val(id),
          path(file), val(nvariants)

    output:
    tuple val(assembly), val(tool), val(version), val(id),
          path("${assembly}.${tool}.${version}.${id}.scores.tsv.gz"),
          path("${assembly}.${tool}.${version}.${id}.scores.tsv.gz.tbi"),
          env(nvariants)

    script:
    if ( tool == 'deepmvp' || tool == 'alphagenome' || tool == 'atsnp') {
        """
        #!/bin/bash
        # Create header file (sanitize any spaces in column names too)
        HEADER_DESC=\$(head -1 ${file} | tr '\t' '|' | tr -s ' ' '_')
        echo "##INFO=<ID=${tool},Number=.,Type=String,Description=\"Format: \${HEADER_DESC}\">" | bgzip -c > ${assembly}.${tool}.${version}.${id}.scores.tsv.gz

        # Format output (split strictly on tabs and replace whitespace with underscores)
        awk 'BEGIN{FS="\t"; OFS="\t"} 
        NR==1 {
            info_col = \$1
            for(i=2;i<=NF;i++) info_col = info_col "|" \$i
            gsub(/[[:space:]]+/, "_", info_col)
            print "CHROM","POS","ID","REF","ALT",info_col
            next                  
        }
        {
            split(\$1,a,":|>")
            merged = \$1
            for(i=2;i<=NF;i++) merged = merged "|" \$i
            gsub(/[[:space:]]+/, "_", merged)
            print a[1],a[2],\$1,a[3],a[4],merged
        }' ${file} | \
        tail -n +2 | \
        sort -k1,1 -k2,2n | \
        bgzip -c >> ${assembly}.${tool}.${version}.${id}.scores.tsv.gz

        # Index the output
        tabix -s1 -b2 -e2 ${assembly}.${tool}.${version}.${id}.scores.tsv.gz

        # Count the number of variants (excluding the ##INFO header line)
        nvariants=\$(zgrep -vc '^#' ${assembly}.${tool}.${version}.${id}.scores.tsv.gz)
        """
    } else {
        println "Tool ${tool} not supported in FORMAT module"
    }
}
