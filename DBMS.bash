#!/bin/bash
cd "$(dirname "$0")"
STORAGE_PATH="./storage"
CURR_DB=""

function main_menu {

    while true; do
        select choice in "Create DB" "List DBs" "Connect to DB" "Drop DB" "Exit"
        do
            case $choice in
                "Create DB")
                    read -p "Enter DB name: " db_name
                    mkdir -p $STORAGE_PATH/$db_name
                    echo "********************************************"
                    echo "Database $db_name created"
                    echo "********************************************"
                    ;;
                "List DBs")
                    echo "********************************************"
                    ls -1 $STORAGE_PATH
                    echo "********************************************"
                    ;;
                "Connect to DB")
                    read -p "Enter DB name: " db_name
                    if [ -d "$STORAGE_PATH/$db_name" ]; then
                        CURR_DB=$db_name
                        return 0
                    else
                        echo "********************************************"
                        echo "Database not found"
                        echo "********************************************"
                    fi
                    ;;
                "Drop DB")
                    read -p "Enter DB name: " db_name
                    if [ -d "$STORAGE_PATH/$db_name" ]; then
                        rm -r "${STORAGE_PATH:?}/${db_name:?}"
                        echo "********************************************"
                        echo "Database $db_name dropped"
                        echo "********************************************"
                    else
                        echo "********************************************"
                        echo "Database not found"
                        echo "********************************************"
                    fi
                    ;;
                "Exit")
                    return 1
                    ;;
                *)
                    echo Invalid choice
                    ;;
            esac
            break
        done
    done

}

function create_table {
    read -p "Enter Table name: " table_name
    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
        echo "********************************************"
        echo "Table $table_name already exists"
        echo "********************************************"
    else
        if [[ ! $table_name =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
            echo "********************************************"
            echo "Invalid table name"
            echo "********************************************"
            return 1
        fi
        touch "$STORAGE_PATH"/"$CURR_DB"/"$table_name"
        read -p "Enter columns names separated by '|': " columns
        IFS='|' read -r -a col_array <<< "$columns"
        typeset -a col_types
        for ((i=0; i<${#col_array[@]}; i++)); do
            read -p "Enter type for ${col_array[i]} (number/string): " type
            if [[ "$type" == "number" || "$type" == "string" ]]; then
                col_types+=("$type")
            else
                echo "********************************************"
                echo "Invalid type. Please enter 'number' or 'string'."
                echo "********************************************"
                i--
            fi
        done
        pk=""
        until [[ " ${col_array[*]} " =~ " ${pk} " ]]; do
            read -p "Enter Primary Key column name: " pk
            if [[ ! " ${col_array[*]} " =~ " ${pk} " ]]; then
                echo "********************************************"
                echo "Column not found in table definition."
                echo "********************************************"
            fi
        done

        echo "${columns}" > "$STORAGE_PATH/$CURR_DB/$table_name"
        (IFS='|'; echo "${col_types[*]}") >> "$STORAGE_PATH/$CURR_DB/$table_name"
        echo "$pk" >> "$STORAGE_PATH/$CURR_DB/$table_name"
        echo "********************************************"
        echo "Table $table_name created"
        echo "********************************************"
    fi
}

function insert_record {
    typeset table_name
    table_name=$1
    typeset -a fields
    typeset -a values
    typeset -a col_types
    typeset pk_col

    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    types_line=$(sed -n '2p' "$STORAGE_PATH/$CURR_DB/$table_name")
    pk_col=$(sed -n '3p' "$STORAGE_PATH/$CURR_DB/$table_name")

    IFS='|' read -r -a fields <<< "$fields_line"
    IFS='|' read -r -a col_types <<< "$types_line"
    
    for ((i=0;i<${#fields[@]};i++)){

        col_name="${fields[$i]}"
        col_type="${col_types[$i]}"

        while true; do
            read -p "Enter $col_name ($col_type): " value
            
            if [ "$value" == "" ]; then
                echo "Value cannot be empty"
                continue
            fi
            if [[ "$value" == *"|"* ]]; then
                 echo "Value cannot contain '|'"
                 continue
            fi

            if [[ "$col_type" == "number" ]]; then
                if [[ ! "$value" =~ ^[+-]?[0-9]+([.][0-9]+)?$ ]]; then
                    echo "Invalid input. Expected number."
                    continue
                fi
            fi

            if [[ "$col_name" == "$pk_col" ]]; then
                 if cut -d'|' -f$((i+1)) "$STORAGE_PATH/$CURR_DB/$table_name" | tail -n +4 | grep -Fxq "$value"; then
                     echo "Primary Key must be unique. Value '$value' already exists."
                     continue
                 fi
            fi
            
            values+=("$value")
            break
        done
    }
    (IFS='|'; echo "${values[*]}") >> "$STORAGE_PATH/$CURR_DB/$table_name" 
    echo "Record inserted successfully"
}

function select_from_table {
    typeset table_name
    table_name=$1
    typeset -a fields
    typeset -A fields_index_map

    IFS='|' read -r -a fields <<< "$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")"
    for ((i=0;i<${#fields[@]};i++)){
        fields_index_map[${fields[$i]}]="$((i+1))"
    }
    
    typeset -a selected_fields
    read -p "show all columns? (y/N) " show_all
    if [[ $show_all =~ ^[y|Y].*$ ]]; then
        for ((i=0; i<${#fields[@]}; i++)); do
            selected_fields+=("$((i+1))")
        done
    else
        for ((i=0;i<${#fields[@]};i++)){
            read -p "show ${fields[i]}? (y/N) " show
            if [[ "$show" =~ ^[y|Y].*$ ]]; then
                selected_fields+=("$((i+1))")
            fi
        }
    fi
    typeset -i field_to_check
    # choose the column for where clause
    read -p "Enter column name for where clause(leave empty to show all rows): " where_column
    if [[ "$where_column" == "" ]]; then
        field_to_check=1
        where_value="*"
    elif [[ ! " ${fields[*]} " =~ " ${where_column} " ]]; then
        echo "Column not found"
        return
    else
        field_to_check=${fields_index_map[$where_column]}
        read -p "Enter value for where clause: " where_value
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
    typeset table_name
    table_name=$1
    
    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    types_line=$(sed -n '2p' "$STORAGE_PATH/$CURR_DB/$table_name")
    pk_col=$(sed -n '3p' "$STORAGE_PATH/$CURR_DB/$table_name")

    IFS='|' read -r -a fields <<< "$fields_line"
    IFS='|' read -r -a col_types <<< "$types_line"

    read -p "Enter Condition Column name: " cond_col
    
    # Check if column exists
    found=0
    for ((i=0;i<${#fields[@]};i++)){
        if [[ "${fields[$i]}" == "$cond_col" ]]; then
            cond_col_index=$((i+1))
            found=1
            break
        fi
    }
    if [ $found -eq 0 ]; then
        echo "Column not found"
        return 1
    fi

    read -p "Enter Condition Value: " cond_val
    
    read -p "Enter Column name to set its new value: " set_col
    # Check if column exists
    found=0
    for ((i=0;i<${#fields[@]};i++)){
        if [[ "${fields[$i]}" == "$set_col" ]]; then
            set_col_index=$((i+1))
            set_col_type="${col_types[$i]}"
            found=1
            break
        fi
    }
    if [ $found -eq 0 ]; then
        echo "Column not found"
        return 1
    fi

    read -p "Enter New Value ($set_col_type): " new_val

    # Type Validation
    if [[ "$set_col_type" == "number" ]]; then
        if [[ ! "$new_val" =~ ^[+-]?[0-9]+([.][0-9]+)?$ ]]; then
            echo "Invalid input. Expected number."
            return 1
        fi
    fi

    # PK Validation if updating PK
    if [[ "$set_col" == "$pk_col" ]]; then
        if cut -d'|' -f1,"$set_col_index" "$STORAGE_PATH/$CURR_DB/$table_name" | tail -n +4 | grep -qx "0|$new_val"; then
             echo "Primary Key must be unique. Value '$new_val' already exists."
             return
        fi
    fi

    awk -v cidx="$cond_col_index" -v cval="$cond_val" -v sidx="$set_col_index" -v sval="$new_val" '
    BEGIN { FS="|"; OFS="|" }
    NR <= 3 { print $0; next }
    ($cidx == cval) { $sidx = sval }
    { print $0 }
    ' "$STORAGE_PATH/$CURR_DB/$table_name" > "$STORAGE_PATH/$CURR_DB/$table_name.tmp" && mv "$STORAGE_PATH/$CURR_DB/$table_name.tmp" "$STORAGE_PATH/$CURR_DB/$table_name"

    echo "********************************************"
    echo "Table updated successfully"
    echo "********************************************"   
}

function delete_rows {
    typeset table_name
    table_name=$1
    
    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    
    IFS='|' read -r -a fields <<< "$fields_line"

    read -p "Enter Condition Column name: " cond_col
    
    found=0
    for ((i=0;i<${#fields[@]};i++)){
        if [[ "${fields[$i]}" == "$cond_col" ]]; then
            cond_col_index=$((i+1))
            found=1
            break
        fi
    }
    if [ $found -eq 0 ]; then
        echo "Column not found"
        return 1
    fi

    read -p "Enter Condition Value: " cond_val

    awk -v cidx="$cond_col_index" -v cval="$cond_val" '
    BEGIN { FS="|"; OFS="|" }
    NR <= 3 { print $0; next }
    ($cidx != cval) { print $0 }
    ' "$STORAGE_PATH/$CURR_DB/$table_name" > "$STORAGE_PATH/$CURR_DB/$table_name.tmp" && mv "$STORAGE_PATH/$CURR_DB/$table_name.tmp" "$STORAGE_PATH/$CURR_DB/$table_name"
    echo "********************************************"
    echo "Table updated successfully"
    echo "********************************************"   
}

function get_table_info {
    typeset table_name
    table_name=$1
    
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

}

function table_operations {
    while true; do
        select choice in "Create Table" "List Tables" "Drop Table" "Insert into Table" "Select From Table" "Delete From Table" "Update Table" "Get Table Info" "SQL Parser" "Back to Main Menu"
        do
            case $choice in
                "Create Table")
                    create_table
                    ;;
                "List Tables")
                    echo "********************************************"
                    echo "Tables in $CURR_DB:"
                    echo "********************************************"
                    ls "$STORAGE_PATH/$CURR_DB"
                    echo "********************************************"
                    ;;
                "Drop Table")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        rm "$STORAGE_PATH/$CURR_DB/$table_name"
                        echo "********************************************"
                        echo "Table $table_name dropped"
                        echo "********************************************"
                    else
                        echo "Table not found"
                    fi
                    ;;
                "Insert into Table")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        insert_record "$table_name"
                    else
                        echo "********************************************"
                        echo "Table not found"
                        echo "********************************************"
                    fi
                    ;;
                "Select From Table")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        select_from_table "$table_name"
                    else
                        echo "********************************************"
                        echo "Table not found"
                        echo "********************************************"
                    fi
                    ;;
                "Delete From Table")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        delete_rows "$table_name"
                    else
                        echo "********************************************"
                        echo "Table not found"
                        echo "********************************************"
                    fi
                    ;;
                "Update Table")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        update_table "$table_name"
                    else
                        echo "********************************************"
                        echo "Table not found"
                        echo "********************************************"
                    fi
                    ;;
                "Get Table Info")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        get_table_info "$table_name"
                    else
                        echo "********************************************"
                        echo "Table not found"
                        echo "********************************************"
                    fi
                    ;;
                "Back to Main Menu")
                    return 1
                    ;;
                "SQL Parser")
                    ./sql_parser.sh "$CURR_DB"
                    ;;
                *)
                    echo Invalid choice
                    ;;
            esac
            break
        done
    done
}

CURR_MENU=main_menu
while true; do
    case $CURR_MENU in
        main_menu)
            if main_menu; then
                echo "********************************************"
                echo "Connected to database $CURR_DB"
                echo "********************************************"
                CURR_MENU=table_operations
            else
                echo "********************************************"
                echo "program exit"
                echo "********************************************"
                exit
            fi
            ;;
        table_operations)
            if ! table_operations; then
                CURR_MENU=main_menu
            fi
            ;;
        *)
            echo "********************************************"
            echo "Invalid menu"
            echo "********************************************"
            ;;
    esac
done