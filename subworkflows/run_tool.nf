#!/usr/bin/env nextflow

nextflow.enable.dsl=2

// Include modules
include { DEEPMVP }     from '../modules/deepmvp/deepmvp.nf'
include { ATSNP }       from '../modules/atsnp/atsnp.nf'
include { ALPHAGENOME } from '../modules/alphagenome/alphagenome.nf'
include { SPLICEAI }    from '../modules/spliceai/spliceai.nf'
include { VEP }         from '../modules/vep/vep.nf'

include { CSQ }         from '../modules/bcftools/csq.nf'

include { FORMAT_VCF }  from '../modules/bcftools/format.nf'
include { FORMAT_TSV }  from '../modules/bcftools/format.nf'
include { CONCATENATE } from '../modules/bcftools/concatenate.nf'

workflow run_tool {
    take:
    variants
    tools

    main:
    variants | combine( tools ) | filter { it.last() == 'vep' }         | VEP
    variants | combine( tools ) | filter { it.last() == 'spliceai' }    | SPLICEAI
    variants | combine( tools ) | filter { it.last() == 'atsnp' }       | ATSNP
    variants | combine( tools ) | filter { it.last() == 'alphagenome' } | ALPHAGENOME

    // bcftools csq feeds DeepMVP only, so it runs only when deepmvp is requested
    variants | combine( tools ) | filter { it.last() == 'deepmvp' }
             | map { [it[0], it[1], it[2], "csq"] }
             | CSQ
             | filter { it.last().toInteger() > 1 }
             | map { [it[3], it[4], it[5], it[6]] }
             | combine( tools ) | filter { it.last() == 'deepmvp' }     | DEEPMVP


    // Tools returning a VCF and tools returning a TSV are converted to the same
    // per-allele table (CHROM POS REF ALT VALUE), one per chunk
    SPLICEAI.out
        | concat(VEP.out)
        | FORMAT_VCF

    DEEPMVP.out
        | concat(ALPHAGENOME.out)
        | concat(ATSNP.out)
        | FORMAT_TSV

    // Concatenate the chunks of each tool
    FORMAT_VCF.out
        | concat(FORMAT_TSV.out)
        | groupTuple(by: [0,1,2])
        | CONCATENATE
        | groupTuple(by: [0,2])
        | set { annotations }

    emit:
    annotations
}

// Workflow
workflow {
    // Define input from file
    variants_ch = Channel.fromPath(params.variants)
        | splitCsv(header: true, sep: ',')
        | map { row -> [ row.id, file(row.file), file(row.index) ]}
    tools_ch = Channel.from( params.tools.split(',') )

    run_tool(variants_ch, tools_ch)
}
