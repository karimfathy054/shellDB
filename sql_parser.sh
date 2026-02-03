#!/bin/bash


# Parse options
T_FLAG=false
while getopts "t" opt; do
  case $opt in
    t)
      T_FLAG=true
      ;;
    \?)
      echo "Invalid option: -$OPTARG" >&2
      exit 1
      ;;
  esac
done
shift $((OPTIND-1))

if [ -z "$1" ]; then
    echo "********************************************"
    echo "Usage: $0 [-t] <database_name>"
    echo "********************************************"
    exit 1
fi

STORAGE_PATH="./storage"
CURR_DB="$1"

if [ ! -d "$STORAGE_PATH/$1" ]; then
    echo "********************************************"
    echo "Database not found"
    echo "********************************************"
    exit 1
fi


function insert_record {

    typeset table_name="$1"
    if [ ! -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
        echo "********************************************"

        echo "Table not found"
        echo "********************************************"

        return 1
    fi
    typeset chosen_fields="$2"
    if [ "$chosen_fields" == "" ]; then
        echo "********************************************"

        echo "Chosen fields is required"
        echo "********************************************"

        return 1
    fi
    typeset values_line="$3"
    if [ "$values_line" == "" ]; then
        echo "********************************************"

        echo "Values line is required"
        echo "********************************************"

        return 1
    fi
    typeset -a fields
    typeset -A fields_index_map
    typeset -a values
    typeset -a col_types
    typeset pk_col

    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    types_line=$(sed -n '2p' "$STORAGE_PATH/$CURR_DB/$table_name")
    pk_col=$(sed -n '3p' "$STORAGE_PATH/$CURR_DB/$table_name")

    IFS='|' read -r -a fields <<< "$fields_line"
    IFS='|' read -r -a col_types <<< "$types_line"
    chosen_fields=$(echo "$chosen_fields" | sed 's/[()]//g')
    values_line=$(echo "$values_line" | sed 's/[()]//g')
    
    IFS=',' read -r -a chosen_fields <<< "$chosen_fields"
    IFS=',' read -r -a values_line <<< "$values_line"

    if [ "${#chosen_fields[@]}" != "${#values_line[@]}" ]; then
        echo "********************************************"
        echo "Number of chosen fields does not match number of values"
        echo "********************************************"

        return 1
    fi
    for ((i=0;i<${#fields[@]};i++)){
        fields_index_map[${fields[$i]}]="$i"
    }
    pk_notNull=false
    for ((i=0;i<${#fields[@]};i++)){
        values[i]=""
    }
    for ((i=0;i<${#chosen_fields[@]};i++)){
        if [[ ! " ${fields[*]} " =~ " ${chosen_fields[i]} " ]]; then
            echo "Column not found" 
            return 1
        fi
        if [[ "${values_line[i]}" == *"|"* ]]; then
                echo "${chosen_fields[i]} Value cannot contain '|'"
                return 1
        fi

        if [[ "${col_types[fields_index_map[${chosen_fields[i]}]]}" == "number" ]]; then
            if [[ ! "${values_line[i]}" =~ ^[+-]?[0-9]+([.][0-9]+)?$ ]]; then
                
                echo "********************************************"
                echo "${chosen_fields[i]} Invalid input. Expected number."
                echo "********************************************"

                return 1
            fi
        fi

        if [[ "${chosen_fields[i]}" == "$pk_col" ]]; then
            if [ "${values_line[i]}" == "" ]; then
                echo "********************************************"
                echo "Primary Key cannot be empty"
                echo "********************************************"

                return 1    
            fi
            if cut -d'|' -f$((fields_index_map[$pk_col]+1)) "$STORAGE_PATH/$CURR_DB/$table_name" | tail -n +4 | grep -Fxq "${values_line[i]}"; then
                echo "********************************************"
                echo "Primary Key must be unique. Value '${values_line[i]}' already exists."
                echo "********************************************"
                return 1
            fi
            pk_notNull=true
        fi
        index=${fields_index_map[${chosen_fields[i]}]}
        values[index]="${values_line[i]}"
    }
    if [[ "$pk_notNull" == "false" ]]; then

        echo "********************************************"
        echo "Primary Key is required"
        echo "********************************************"

        return 1
    fi
    (IFS='|'; echo "${values[*]}") >> "$STORAGE_PATH/$CURR_DB/$table_name" 
    echo "********************************************"
    echo "Record inserted successfully"
    echo "********************************************"

}

function select_from_table {
    
    typeset table_name="$1"
    if [ ! -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
        echo "********************************************"
        echo "Table not found"
        echo "********************************************"

        return 1
    fi
    typeset chosen_fields="$2"
    if [ "$chosen_fields" == "" ]; then
        echo "********************************************"
        echo "Chosen fields is required"
        echo "********************************************"

        return 1
    fi
    typeset condition="$3"
    typeset -a fields
    typeset -A fields_index_map

    IFS='|' read -r -a fields <<< "$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")"
    IFS=',' read -r -a chosen_fields <<< "$chosen_fields"

    for ((i=0;i<${#fields[@]};i++)){
        fields_index_map[${fields[$i]}]="$((i+1))"
    }
    typeset -a selected_fields
    if [[ "${chosen_fields[0]}" == "*" ]]; then
        for ((i=0;i<${#fields[@]};i++)){
            selected_fields+=("$((i+1))")
        }
    else
        for ((i=0;i<${#chosen_fields[@]};i++)){
            if [[ ! " ${fields[*]} " =~ " ${chosen_fields[i]} " ]]; then
                echo "********************************************"
                echo "Column not found"
                echo "********************************************"
                return 1
            fi
            selected_fields+=("${fields_index_map[${chosen_fields[i]}]}")
        }
    fi
    typeset -i field_to_check
    cond_field=$(echo "$condition" | cut -d'=' -f1)
    cond_value=$(echo "$condition" | cut -d'=' -f2)
    if [[ "$condition" == "" ]]; then
        field_to_check=1
        where_value="*"
    elif [[ ! " ${fields[*]} " =~ " ${cond_field} " ]]; then
        echo "********************************************"
        echo "Column not found"
        echo "********************************************"
        return 1
    else
        field_to_check="${fields_index_map[${cond_field}]}"
        where_value="${cond_value}"
    fi

    echo ""
    echo "********************************************"
    echo "results:"
    echo "********************************************"
    awk -F'|' -v f2c="$field_to_check" -v wv="$where_value" -v sf="${selected_fields[*]}" '
        BEGIN { n = split(sf, sel, " "); OFS="|"; ORS="\n" }
        NR == 1 {
            for (i = 1; i <= n; i++) {
                printf "%s%s", $(sel[i]), (i == n ? ORS : OFS)
            }
            next
        }
        NR < 4 { next }
        ((wv == "*") || ($f2c == wv)) {
            for (i = 1; i <= n; i++) {
                printf "%s%s", $(sel[i]), (i == n ? ORS : OFS)
            }
        }' "$STORAGE_PATH/$CURR_DB/$table_name" | column -t -s "|" 
    echo "********************************************"
       
}

function update_table {

    typeset table_name="$1"
    typeset set_line="$2"
    typeset where_clause="$3"

    if [ ! -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
        echo "********************************************"
        echo "Table not found"
        echo "********************************************"

        return 1
    fi

    if [ "$set_line" == "" ]; then
        echo "********************************************"
        echo "Set clause is required"
        echo "********************************************"

        return 1
    fi

    if [ "$where_clause" == "" ]; then
        echo "********************************************"
        echo "Where clause is required"
        echo "********************************************"

        return 1
    fi

    typeset -A fields_index_map


    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    types_line=$(sed -n '2p' "$STORAGE_PATH/$CURR_DB/$table_name")
    pk_col=$(sed -n '3p' "$STORAGE_PATH/$CURR_DB/$table_name")

    IFS='|' read -r -a fields <<< "$fields_line"
    IFS='|' read -r -a col_types <<< "$types_line"

    IFS='=' read -r -a set_line <<< "$set_line"
    IFS='=' read -r -a where_clause <<< "$where_clause"

    for ((i=0;i<${#fields[@]};i++)){
        fields_index_map[${fields[$i]}]="$((i+1))"
    }

    condition_field="${where_clause[0]}"
    condition_value="${where_clause[1]}"

    set_field="${set_line[0]}"
    set_value="${set_line[1]}"

    if [[ ! " ${fields[*]} " =~ " $condition_field " ]]; then
        echo "********************************************"
        echo "Column not found"
        echo "********************************************"

        return 1
    fi

    if [[ ! " ${fields[*]} " =~ " $set_field " ]]; then
        echo "********************************************"
        echo "Column not found"
        echo "********************************************"

        return 1
    fi

    if [[ "${col_types[fields_index_map[$set_field]-1]}" == "number" ]]; then
        if [[ ! "$set_value" =~ ^[+-]?[0-9]+([.][0-9]+)?$ ]]; then
            echo "********************************************"
            echo "Invalid input. Expected number."
            echo "********************************************"

            return 1
        fi
    fi

    if [[ "${col_types[fields_index_map[$condition_field]-1]}" == "number" ]]; then
        if [[ ! "$condition_value" =~ ^[+-]?[0-9]+([.][0-9]+)?$ ]]; then
            echo "********************************************"
            echo "Invalid input. Expected number."
            echo "********************************************"

            return 1
        fi
    fi

    cond_col_index=${fields_index_map[$condition_field]}
    set_col_index=${fields_index_map[$set_field]}


    awk -v cidx="$cond_col_index" -v cval="$condition_value" -v sidx="$set_col_index" -v sval="$set_value" '
    BEGIN { FS="|"; OFS="|" }
    NR <= 3 { print $0; next }
    ($cidx == cval) { $sidx = sval }
    { print $0 }
    ' "$STORAGE_PATH/$CURR_DB/$table_name" > "$STORAGE_PATH/$CURR_DB/$table_name.tmp" && mv "$STORAGE_PATH/$CURR_DB/$table_name.tmp" "$STORAGE_PATH/$CURR_DB/$table_name"
    
    echo "********************************************"
    echo "Table updated successfully"
    echo "********************************************"  
}

function delete_from_table {

    typeset table_name="$1"
    typeset where_clause="$2"

    if [ ! -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
        echo "********************************************"
        echo "Table not found"
        echo "********************************************"

        return 1
    fi

    if [ "$where_clause" == "" ]; then
        echo "********************************************"
        echo "Where clause is required"
        echo "********************************************"

        return 1
    fi

    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    IFS='|' read -r -a fields <<< "$fields_line"

    cond_col="$(echo $where_clause | cut -d'=' -f1)"
    cond_val="$(echo $where_clause | cut -d'=' -f2)"

    found=0
    for ((i=0;i<${#fields[@]};i++)){
        if [[ "${fields[$i]}" == "$cond_col" ]]; then
            cond_col_index=$((i+1))
            found=1
            break
        fi
    }
    if [ $found -eq 0 ]; then
        echo "********************************************"
        echo "Column not found"
        echo "********************************************"

        return 1
    fi

    awk -v cidx="$cond_col_index" -v cval="$cond_val" '
    BEGIN { FS="|"; OFS="|" }
    NR <= 3 { print $0; next }
    ($cidx != cval) { print $0 }
    ' "$STORAGE_PATH/$CURR_DB/$table_name" > "$STORAGE_PATH/$CURR_DB/$table_name.tmp" && mv "$STORAGE_PATH/$CURR_DB/$table_name.tmp" "$STORAGE_PATH/$CURR_DB/$table_name"
    echo "********************************************"
    echo "Table updated successfully"
    echo "********************************************"  
}
function drop_table {
    typeset table_name="$1"
    if [ ! -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
        echo "********************************************"
        echo "Table not found"
        echo "********************************************"

        return 1
    fi
    rm "$STORAGE_PATH/$CURR_DB/$table_name"
    echo "********************************************"
    echo "Table dropped successfully"
    echo "********************************************"  
}

function create_table {
    typeset table_name="$1"
    typeset columns="$2"
    typeset primary_key="$3"
    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
        echo "********************************************"
        echo "Table already exists"
        echo "********************************************"

        return 1
    fi
    touch "$STORAGE_PATH/$CURR_DB/$table_name"
    columns=$(echo "$columns" | sed 's/[()]//g')
    IFS=',' read -r -a columns_array <<< "$columns"
    typeset -a col_names
    typeset -a col_types
    for col in "${columns_array[@]}"; do
        col_name=$(echo "$col" | cut -d':' -f1)
        col_type=$(echo "$col" | cut -d':' -f2)
        if [[ "$col_type" != "number" && "$col_type" != "string" ]]; then
            echo "********************************************"
            echo "Invalid column type"
            echo "********************************************"
            return 1
        fi
        col_names+=("$col_name")
        col_types+=("$col_type")
    done
    
    (IFS='|'; echo "${col_names[*]}") > "$STORAGE_PATH/$CURR_DB/$table_name"
    (IFS='|'; echo "${col_types[*]}") >> "$STORAGE_PATH/$CURR_DB/$table_name"
    echo "$primary_key" >> "$STORAGE_PATH/$CURR_DB/$table_name"
    echo "********************************************"
    echo "Table created successfully"
    echo "********************************************"  
}

function get_table_info {
    typeset table_name
    table_name=$1

    if [ ! -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
        echo "********************************************"
        echo "Table not found"
        echo "********************************************"
        return 1
    fi
    
    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    types_line=$(sed -n '2p' "$STORAGE_PATH/$CURR_DB/$table_name")
    pk_col=$(sed -n '3p' "$STORAGE_PATH/$CURR_DB/$table_name")

    IFS='|' read -r -a fields <<< "$fields_line"
    IFS='|' read -r -a col_types <<< "$types_line"

    echo "********************************************"
    echo "Table: $table_name"
    echo "********************************************"
    echo "Fields: "
    for ((i=0;i<${#fields[@]};i++)){
        echo "${fields[$i]}: ${col_types[$i]}"
    }
    echo "Primary Key: $pk_col"
    echo "********************************************"
}
function sql_parser {
    query="$(echo "$query" | tr '[:upper:]' '[:lower:]' | sed 's/[[:space:]]\+/ /g')"
    IFS=' ' read -r -a query_array <<< "$query"
    
    case "${query_array[0]}" in
        # select col1,col2,col3 from table_name where condition
        "select")
            select_from_table "${query_array[3]}" "${query_array[1]}" "${query_array[5]}"
            ;;
        # insert into table_name (col1,col2,col3) values (val1,val2,val3)
        "insert")
            insert_record "${query_array[2]}" "${query_array[3]}" "${query_array[5]}"
            ;;
        # update table_name set col1=val1 where condition
        "update")
            update_table "${query_array[1]}" "${query_array[3]}" "${query_array[5]}"
            ;;
        # delete from table_name where condition
        "delete")
            delete_from_table "${query_array[2]}" "${query_array[4]}"
            ;;
        # drop table_name
        "drop")
            drop_table "${query_array[1]}"
            ;;
        # create table_name (col1:type,col2:type,col3:type) primary_key col1
        "create")
            create_table "${query_array[1]}" "${query_array[2]}" "${query_array[4]}"
            ;;

        "list")
            echo "********************************************"
            echo "Tables in $CURR_DB:"
            echo "********************************************"
            ls "$STORAGE_PATH/$CURR_DB"
            echo "********************************************"
            ;;
        "info")
            get_table_info "${query_array[1]}"
            ;;
        "exit")
            exit 0
            ;;
        *)  
            echo "Invalid query"
            ;;
    esac
}
if [[ "$T_FLAG" == "true" ]]; then
    if read -r query; then
        sql_parser
    fi
else
    while true; do
        if ! read -p "$CURR_DB> " query; then
            break # Exit loop on EOF (Ctrl+D)
        fi
        
        if [ "$query" == "exit" ]; then
            break
        fi
        sql_parser
    done
fi
